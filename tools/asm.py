"""
asm.py - a small two-pass SM83 (Game Boy CPU) assembler in plain Python.

The syntax is a subset of RGBDS, so the game's .asm files read like normal
Game Boy assembly:

    SECTION "Main", ROM0[$0150]     ; ROM0 / ROMX / WRAM0 / HRAM / SRAM, [addr] optional
    SECTION "Game", ROMX[$4000], BANK[2]   ; switchable ROM ($4000-$7FFF) in bank 2
    DEF SPEED EQU 1                 ; constants (DEF is optional)
    Label:                          ; global label ("Label::" works too)
    .loop:                          ; local label, scoped to the last global
        ld a, [hl+]
        jr nz, .loop
        db 1, 2, "TEXT", HIGH(Label), LOW(Label)
        dw Label
        ds 16                       ; reserve (RAM) or zero-fill (ROM)
    ALIGN 16                    ; pad to a multiple of 16
    INCLUDE "file.inc"              ; path relative to the including file

Numbers: 123, $7F, %1010, 'A'. Expressions use + - * / % << >> & | ^ ~ ( )
plus HIGH(x), LOW(x) and BANK(label) (0 for ROM0). Instruction sizes never depend on values, so two
passes are always enough.
"""

import os
import re
import sys

R8 = {'b': 0, 'c': 1, 'd': 2, 'e': 3, 'h': 4, 'l': 5, '[hl]': 6, 'a': 7}
R16 = {'bc': 0, 'de': 1, 'hl': 2, 'sp': 3}
R16STK = {'bc': 0, 'de': 1, 'hl': 2, 'af': 3}
COND = {'nz': 0, 'z': 1, 'nc': 2, 'c': 3}
ALU = {'add': 0, 'adc': 1, 'sub': 2, 'sbc': 3, 'and': 4, 'xor': 5, 'or': 6, 'cp': 7}
CBROT = {'rlc': 0, 'rrc': 1, 'rl': 2, 'rr': 3, 'sla': 4, 'sra': 5, 'swap': 6, 'srl': 7}
SIMPLE = {'nop': [0x00], 'halt': [0x76], 'di': [0xF3], 'ei': [0xFB], 'daa': [0x27],
          'cpl': [0x2F], 'scf': [0x37], 'ccf': [0x3F], 'rlca': [0x07], 'rrca': [0x0F],
          'rla': [0x17], 'rra': [0x1F], 'reti': [0xD9], 'stop': [0x10, 0x00]}
SECT_BASE = {'ROM0': 0x0000, 'ROMX': 0x4000, 'WRAM0': 0xC000, 'HRAM': 0xFF80, 'SRAM': 0xA000}
ROM_SECTS = ('ROM0', 'ROMX')


class AsmError(Exception):
    pass


def split_operands(s):
    """Split on commas that are not inside quotes, brackets or parentheses."""
    out, depth, cur, q = [], 0, '', None
    for ch in s:
        if q:
            cur += ch
            if ch == q:
                q = None
        elif ch in '"\'':
            q = ch
            cur += ch
        elif ch in '([':
            depth += 1
            cur += ch
        elif ch in ')]':
            depth -= 1
            cur += ch
        elif ch == ',' and depth == 0:
            out.append(cur.strip())
            cur = ''
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


def strip_comment(line):
    q = None
    for i, ch in enumerate(line):
        if q:
            if ch == q:
                q = None
        elif ch in '"\'':
            q = ch
        elif ch == ';':
            return line[:i]
    return line


class Assembler:
    def __init__(self, rom_size=32768):
        self.rom_size = rom_size
        self.symbols = {}
        self.banks = {}
        self.bank = 0
        self.rom = bytearray(b'\xff' * rom_size)
        self.used = bytearray(rom_size)

    # ---------- source loading ----------
    def load(self, path):
        lines = []
        base = os.path.dirname(path)
        with open(path) as f:
            for n, raw in enumerate(f, 1):
                text = strip_comment(raw.rstrip('\n'))
                m = re.match(r'\s*INCLUDE\s+"([^"]+)"', text, re.I)
                if m:
                    lines += self.load(os.path.join(base, m.group(1)))
                else:
                    lines.append((path, n, text))
        return lines

    # ---------- expressions ----------
    def value(self, expr, ctx, need=True):
        e = expr.strip()
        e = re.sub(r"'(\\?.)'", lambda m: str(ord(m.group(1)[-1])), e)
        e = re.sub(r'"(.)"', lambda m: str(ord(m.group(1))), e)
        e = re.sub(r'\$([0-9A-Fa-f]+)', lambda m: str(int(m.group(1), 16)), e)
        e = re.sub(r'(?<![\w)])%([01]+)', lambda m: str(int(m.group(1), 2)), e)
        e = re.sub(r'\bHIGH\(', '_hi(', e)
        e = re.sub(r'\bLOW\(', '_lo(', e)

        def bank(m):
            full = self.scope + m.group(1) if m.group(1).startswith('.') else m.group(1)
            if full in self.banks:
                return str(self.banks[full])
            if need:
                raise AsmError(f'unknown label in BANK(): {full}')
            return '0'
        e = re.sub(r'\bBANK\(\s*(\.?[A-Za-z_][\w.]*)\s*\)', bank, e)

        def sym(m):
            name = m.group(0)
            if name in ('_hi', '_lo'):
                return name
            full = self.scope + name if name.startswith('.') else name
            if full in self.symbols:
                return str(self.symbols[full])
            if need:
                raise AsmError(f'unknown symbol {full}')
            return '0'
        e = re.sub(r'\.?[A-Za-z_][\w.]*', sym, e)
        e = e.replace('/', '//')
        try:
            return int(eval(e, {'__builtins__': {}},
                            {'_hi': lambda v: (v >> 8) & 0xFF, '_lo': lambda v: v & 0xFF}))
        except AsmError:
            raise
        except Exception as ex:
            raise AsmError(f'bad expression "{expr}": {ex}')

    # ---------- instruction encoding ----------
    def encode(self, mn, ops, ctx, final):
        """Return the instruction bytes (values are 0 in pass 1)."""
        v = lambda x: self.value(x, ctx, need=final)
        lo = [o.lower().replace(' ', '') for o in ops]
        n = len(ops)

        def mem(o):          # "[expr]" -> "expr" or None
            return o[1:-1] if o.startswith('[') and o.endswith(']') else None

        def imm8(x):
            val = v(x)
            if final and not -128 <= val <= 255:
                raise AsmError(f'8-bit value out of range: {x} = {val}')
            return val & 0xFF

        def imm16(x):
            val = v(x) & 0xFFFF
            return [val & 0xFF, val >> 8]

        if mn in SIMPLE and n == 0:
            return list(SIMPLE[mn])

        if mn == 'ld':
            d, s = lo
            table = {('[bc]', 'a'): 0x02, ('[de]', 'a'): 0x12, ('a', '[bc]'): 0x0A,
                     ('a', '[de]'): 0x1A, ('[hl+]', 'a'): 0x22, ('[hli]', 'a'): 0x22,
                     ('a', '[hl+]'): 0x2A, ('a', '[hli]'): 0x2A, ('[hl-]', 'a'): 0x32,
                     ('[hld]', 'a'): 0x32, ('a', '[hl-]'): 0x3A, ('a', '[hld]'): 0x3A,
                     ('[c]', 'a'): 0xE2, ('a', '[c]'): 0xF2, ('sp', 'hl'): 0xF9,
                     ('[$ff00+c]', 'a'): 0xE2, ('a', '[$ff00+c]'): 0xF2}
            if (d, s) in table:
                return [table[(d, s)]]
            if d in R8 and s in R8:
                if d == s == '[hl]':
                    raise AsmError('ld [hl],[hl] is halt')
                return [0x40 | R8[d] << 3 | R8[s]]
            if d in R8 and mem(s) is None:
                return [0x06 | R8[d] << 3, imm8(ops[1])]
            if d == 'hl' and s.startswith('sp+'):
                return [0xF8, imm8(ops[1].replace(' ', '')[3:])]
            if d in R16 and mem(s) is None:
                return [0x01 | R16[d] << 4] + imm16(ops[1])
            if mem(d) is not None and s == 'a':
                return [0xEA] + imm16(mem(ops[0].strip()))
            if d == 'a' and mem(s) is not None:
                return [0xFA] + imm16(mem(ops[1].strip()))
            if mem(d) is not None and s == 'sp':
                return [0x08] + imm16(mem(ops[0].strip()))
            raise AsmError(f'bad ld operands: {ops}')

        if mn == 'ldh':
            d, s = lo
            if d in ('[c]', '[$ff00+c]') and s == 'a':
                return [0xE2]
            if d == 'a' and s in ('[c]', '[$ff00+c]'):
                return [0xF2]
            if mem(d) is not None and s == 'a':
                a = v(mem(ops[0].strip()))
                return [0xE0, (a - 0xFF00 if a >= 0xFF00 else a) & 0xFF]
            if d == 'a' and mem(s) is not None:
                a = v(mem(ops[1].strip()))
                return [0xF0, (a - 0xFF00 if a >= 0xFF00 else a) & 0xFF]
            raise AsmError(f'bad ldh operands: {ops}')

        if mn in ('push', 'pop') and n == 1 and lo[0] in R16STK:
            return [(0xC5 if mn == 'push' else 0xC1) | R16STK[lo[0]] << 4]

        if mn in ALU:
            if n == 2 and lo[0] == 'a':
                ops, lo, n = ops[1:], lo[1:], 1
            if n == 2 and mn == 'add' and lo[0] == 'hl' and lo[1] in R16:
                return [0x09 | R16[lo[1]] << 4]
            if n == 2 and mn == 'add' and lo[0] == 'sp':
                return [0xE8, imm8(ops[1])]
            if n == 1:
                if lo[0] in R8:
                    return [0x80 | ALU[mn] << 3 | R8[lo[0]]]
                return [0xC6 | ALU[mn] << 3, imm8(ops[0])]
            raise AsmError(f'bad {mn} operands: {ops}')

        if mn in ('inc', 'dec') and n == 1:
            if lo[0] in R8:
                return [(0x04 if mn == 'inc' else 0x05) | R8[lo[0]] << 3]
            if lo[0] in R16:
                return [(0x03 if mn == 'inc' else 0x0B) | R16[lo[0]] << 4]

        if mn == 'jp':
            if n == 1 and lo[0] in ('hl', '[hl]'):
                return [0xE9]
            if n == 1:
                return [0xC3] + imm16(ops[0])
            if lo[0] in COND:
                return [0xC2 | COND[lo[0]] << 3] + imm16(ops[1])
        if mn == 'call':
            if n == 1:
                return [0xCD] + imm16(ops[0])
            if lo[0] in COND:
                return [0xC4 | COND[lo[0]] << 3] + imm16(ops[1])
        if mn == 'jr':
            tgt, op = (ops[0], 0x18) if n == 1 else (ops[1], 0x20 | COND[lo[0]] << 3)
            if final:
                off = v(tgt) - (self.pc + 2)
                if not -128 <= off <= 127:
                    raise AsmError(f'jr out of range ({off}) to {tgt}')
                return [op, off & 0xFF]
            return [op, 0]
        if mn == 'ret':
            if n == 0:
                return [0xC9]
            return [0xC0 | COND[lo[0]] << 3]
        if mn == 'rst' and n == 1:
            return [0xC7 | (v(ops[0]) & 0x38)]
        if mn in CBROT and n == 1 and lo[0] in R8:
            return [0xCB, CBROT[mn] << 3 | R8[lo[0]]]
        if mn in ('bit', 'res', 'set') and n == 2 and lo[1] in R8:
            b = v(ops[0]) & 7 if final else 0
            base = {'bit': 0x40, 'res': 0x80, 'set': 0xC0}[mn]
            return [0xCB, base | b << 3 | R8[lo[1]]]
        raise AsmError(f'unknown instruction: {mn} {", ".join(ops)}')

    # ---------- passes ----------
    def run_pass(self, lines, final):
        self.scope = ''
        sect_pc = dict(SECT_BASE)
        self.sect = 'ROM0'
        self.bank = 0
        self.pc = 0
        for path, n, text in lines:
            ctx = f'{os.path.basename(path)}:{n}'
            try:
                self.line(text, final, sect_pc)
            except AsmError as e:
                raise AsmError(f'{ctx}: {e}\n    {text.strip()}')

    def line(self, text, final, sect_pc):
        s = text.strip()
        if not s:
            return
        m = re.match(r'SECTION\s+"[^"]*"\s*,\s*(\w+)(?:\s*\[([^\]]+)\])?(?:\s*,\s*BANK\s*\[([^\]]+)\])?$', s, re.I)
        if m:
            sect_pc[(self.sect, self.bank)] = self.pc
            self.sect = m.group(1).upper()
            if self.sect not in SECT_BASE:
                raise AsmError(f'unknown section type {self.sect}')
            self.bank = self.value(m.group(3), '', True) if m.group(3) else (1 if self.sect == 'ROMX' else 0)
            if self.sect == 'ROMX' and not 1 <= self.bank < self.rom_size // 0x4000:
                raise AsmError(f'bank {self.bank} is outside the ROM')
            key = (self.sect, self.bank)
            self.pc = (self.value(m.group(2), '', True) if m.group(2)
                       else sect_pc.get(key, SECT_BASE[self.sect]))
            return
        m = re.match(r'(?:DEF\s+)?([A-Za-z_]\w*)\s+(?:EQU|=)\s+(.+)$', s, re.I)
        if m:
            val = self.value(m.group(2), '', need=final)
            if final and m.group(1) in self.symbols and self.symbols[m.group(1)] != val:
                raise AsmError(f'{m.group(1)} redefined')
            self.symbols[m.group(1)] = val
            return
        m = re.match(r'(\.?[A-Za-z_][\w.]*)::?(\s+.*)?$', s)
        if m:
            name = m.group(1)
            if name.startswith('.'):
                name = self.scope + name
            else:
                self.scope = name
            if not final and name in self.symbols:
                raise AsmError(f'duplicate label {name}')
            self.symbols[name] = self.pc
            if self.sect in ROM_SECTS:
                self.banks[name] = self.bank
            s = (m.group(2) or '').strip()
            if not s:
                return
        parts = s.split(None, 1)
        mn = parts[0].lower()
        ops = split_operands(parts[1]) if len(parts) > 1 else []
        if mn == 'align':                   # ALIGN n: pad to a multiple of n
            n = self.value(ops[0], '', True)
            pad = (-self.pc) % n
            self.put([0] * pad, final, emit=(self.sect in ROM_SECTS))
            return
        if mn in ('db', 'dw', 'ds'):
            data = []
            if mn == 'ds':
                count = self.value(ops[0], '', True)
                fill = self.value(ops[1], '', final) if len(ops) > 1 else 0
                data = [fill & 0xFF] * count
            for o in ops if mn != 'ds' else []:
                if o.startswith('"'):
                    data += [ord(c) for c in o[1:-1]]
                elif mn == 'db':
                    val = self.value(o, '', final)
                    if final and not -128 <= val <= 255:
                        raise AsmError(f'db value out of range: {o}')
                    data.append(val & 0xFF)
                else:
                    val = self.value(o, '', final) & 0xFFFF
                    data += [val & 0xFF, val >> 8]
            self.put(data, final, emit=(self.sect in ROM_SECTS))
            return
        if self.sect not in ROM_SECTS:
            raise AsmError('code outside a ROM section')
        self.put(self.encode(mn, ops, '', final), final)

    def offset(self, pc):
        """File offset of address pc in the current section."""
        if self.sect == 'ROM0':
            if pc >= 0x4000:
                raise AsmError(f'ROM0 overflow at ${pc:04X}')
            return pc
        if not 0x4000 <= pc < 0x8000:
            raise AsmError(f'bank {self.bank} overflow at ${pc:04X}')
        return self.bank * 0x4000 + pc - 0x4000

    def put(self, data, final, emit=True):
        if emit and final:
            for i, b in enumerate(data):
                a = self.offset(self.pc + i)
                if a >= len(self.rom):
                    raise AsmError(f'ROM overflow at ${a:05X}')
                if self.used[a]:
                    raise AsmError(f'overlapping code at ${a:05X}')
                self.rom[a] = b
                self.used[a] = 1
        self.pc += len(data)

    def assemble(self, path, predefined=None):
        lines = self.load(path)
        self.symbols = dict(predefined or {})
        self.run_pass(lines, final=False)
        first = dict(self.symbols)
        self.rom = bytearray(b'\xff' * self.rom_size)
        self.used = bytearray(self.rom_size)
        self.run_pass(lines, final=True)
        for k in first:
            if first[k] != self.symbols[k]:
                raise AsmError(f'symbol {k} moved between passes')
        return self.rom, self.symbols


if __name__ == '__main__':
    rom, syms = Assembler().assemble(sys.argv[1])
    open(sys.argv[2], 'wb').write(rom)
