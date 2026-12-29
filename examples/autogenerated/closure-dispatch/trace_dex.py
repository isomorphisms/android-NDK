"""Instruction observer for single-class managed Int32 and Text fixtures.

External calls cost one invoke. No inference about ART/JIT, library-internal
allocations or wall time. Unimplemented paths raise. Static counts include
explicit nops and exclude packed-switch payload data.
"""
from collections import Counter
from dataclasses import dataclass, field
from operator import add, sub, mul, eq, ne, lt, ge, gt, le
from pathlib import Path
from struct import unpack_from
from zlib import adler32


NODE, BIG = "Ljava/util/ArrayList;", "Ljava/math/BigInteger;"
INT, TEXT = "Ljava/lang/Integer;", "Ljava/lang/String;"
APPLY = "__idricApply"


@dataclass
class Stats:
    instructions: int = 0
    allocations: int = 0
    nodes: int = 0
    copies: int = 0
    copied_slots: int = 0
    comparisons: int = 0
    matches: int = 0
    misses: int = 0
    branches: int = 0
    switches: int = 0
    executed: Counter = field(default_factory=Counter)
    edges: Counter = field(default_factory=Counter)
    calls: Counter = field(default_factory=Counter)
    targets: Counter = field(default_factory=Counter)
    matched: Counter = field(default_factory=Counter)
    tested: list = field(default_factory=list)
    allocations_by_type: Counter = field(default_factory=Counter)


@dataclass
class Number:
    # Constructor receivers can have several aliases after invoke placement.
    value: int | None = None
    owner: str = BIG


def signed(n, bits=32):
    sign = 1 << (bits - 1)
    return (n + sign) % (2 * sign) - sign


def word32(code, i):
    return signed(code[i] | code[i + 1] << 16)


def positions(code):
    """Walk code units using the formats emitted by Backend.DEX.Encode."""
    i = 0
    while i < len(code):
        op = code[i] & 255
        if code[i] == 0x0100:
            i += 4 + 2 * code[i + 1]
            continue
        yield i
        if op in (2, 5, 8, 0x13, 0x16, 0x1a, 0x1f, 0x22, 0x29) or (
                0x2f <= op <= 0x3d or 0x44 <= op <= 0x6d or 0x90 <= op <= 0xaf):
            i += 2
        elif op in (3, 6, 9, 0x14, 0x2a, 0x2b) or 0x6e <= op <= 0x78:
            i += 3
        elif op == 0x18:
            i += 5
        elif code[i] == 0 or op in (0x21, 0x27, 0x28) or 1 <= op <= 0x12 or 0x7b <= op <= 0x8f:
            i += 1
        else:
            raise ValueError(f"unsupported instruction {code[i]:04x} at {i}")
    if i != len(code):
        raise ValueError("truncated code item")


class Dex:
    def __init__(self, path):
        data = Path(path).read_bytes()
        if data[:8] != b"dex\n035\0" or adler32(data[12:]) != unpack_from("<I", data, 8)[0]:
            raise ValueError("expected checksummed DEX 035")

        def uleb(offset):
            value = 0
            for shift in range(0, 35, 7):
                byte = data[offset]
                offset += 1
                value |= (byte & 127) << shift
                if byte < 128:
                    return value, offset
            raise ValueError("invalid ULEB128")

        def table(header, size, fmt):
            count, start = unpack_from("<II", data, header)
            return [unpack_from(fmt, data, start + size * n) for n in range(count)]

        self.strings = []
        for offset, in table(56, 4, "<I"):
            _, start = uleb(offset)
            raw = data[start:data.index(0, start)].replace(b"\xc0\x80", b"\0")
            text = raw.decode("utf8", "surrogatepass")
            self.strings.append(text.encode("utf-16-le", "surrogatepass").decode("utf-16-le"))
        self.types = [self.strings[i] for i, in table(64, 4, "<I")]
        self.fields = [(self.types[t], self.strings[n]) for t, _, n in table(80, 8, "<HHI")]
        self.methods = [(self.types[t], self.strings[n]) for t, _, n in table(88, 8, "<HHI")]
        [(owner, offset)] = table(96, 32, "<I20xI")
        self.owner = self.types[owner]
        counts = []
        for _ in range(4):
            count, offset = uleb(offset)
            counts.append(count)
        static, instance, direct, virtual = counts
        if static or instance or virtual:
            raise ValueError("expected static methods only")
        self.code, self.by_method, self.order = {}, {}, []
        method_id = 0
        for _ in range(direct):
            delta, offset = uleb(offset)
            method_id += delta
            flags, offset = uleb(offset)
            start, offset = uleb(offset)
            owner, name = self.methods[method_id]
            if owner != self.owner or name in self.code or not flags & 8 or not start:
                raise ValueError(f"unsupported method {name}")
            registers, inputs, length = unpack_from("<HH8xI", data, start)
            code = unpack_from(f"<{length}H", data, start + 16)
            steps = tuple(positions(code))
            self.code[name] = registers, inputs, code, dict(zip(steps, steps[1:] + (length,)))
            self.by_method[name] = len(steps)
            if name == APPLY:
                self.order = [self.strings[code[i + 1]] for i in steps if code[i] & 255 == 0x1a]
        self.generated = sum(self.by_method.values())

    def run(self, method, *args):
        stats = Stats()
        return self._call(method, args, stats), stats

    def _call(self, name, args, s):
        count, inputs, code, following = self.code[name]
        if inputs != len(args):
            raise ValueError(f"{name} expected {inputs} register words")
        r = [None] * (count - inputs) + list(args)
        pc, result = 0, None
        while True:
            i = pc
            pc = following[i]
            op, a = code[i] & 255, code[i] >> 8
            x, y = a & 15, a >> 4
            b = code[i + 1] if pc > i + 1 else None
            s.instructions += 1
            s.executed[name] += 1
            if s.instructions > 50_000_000:
                raise RuntimeError("instruction limit exceeded")
            if op == 0:
                continue
            if op in (1, 4, 7, 0x81):  # wide values kept in the low register
                r[x] = r[y]
            elif op in (2, 5, 8):
                r[a] = r[b]
            elif op in (3, 6, 9):
                r[b] = r[code[i + 2]]
            elif op in (10, 11, 12):
                r[a] = result
            elif op in (0xf, 0x10, 0x11):
                return r[a]
            elif op == 0x12:
                r[x] = signed(y, 4)
            elif op == 0x13:
                r[a] = signed(b, 16)
            elif op == 0x14:
                r[a] = word32(code, i + 1)
            elif op == 0x1a:
                r[a] = self.strings[b]
            elif op == 0x1f:
                kind = self.types[b]
                value = r[a]
                if value != 0 and not ((kind == NODE and isinstance(value, list)) or
                                       (kind == TEXT and isinstance(value, str)) or
                                       (isinstance(value, Number) and kind == value.owner)):
                    raise TypeError(f"{name} at {i}: invalid cast to {kind}")
            elif op == 0x22:
                kind = self.types[b]
                s.allocations_by_type[kind] += 1
                s.allocations += 1
                s.nodes += kind == NODE
                r[a] = {NODE: list, BIG: Number, "Ljava/lang/StringBuilder;": list}[kind]()
            elif op == 0x62:
                owner, field_name = self.fields[b]
                if owner != BIG:
                    raise ValueError(f"unsupported field {owner}.{field_name}")
                r[a] = Number({"ZERO": 0, "ONE": 1, "TEN": 10}[field_name])
            elif op in (0x28, 0x29, 0x2a):
                pc = i + (signed(a, 8) if op == 0x28 else
                          signed(b, 16) if op == 0x29 else word32(code, i + 1))
            elif op == 0x2b:
                s.switches += 1
                table = i + word32(code, i + 1)
                if table < 0 or table % 2 or code[table] != 0x100:
                    raise ValueError("invalid packed switch")
                slot = r[a] - word32(code, table + 2)
                if 0 <= slot < code[table + 1]:
                    pc = i + word32(code, table + 4 + 2 * slot)
            elif 0x32 <= op <= 0x39:
                s.branches += 1
                left, right = (r[x], r[y]) if op < 0x38 else (r[a], 0)
                if (eq, ne, lt, ge, gt, le, eq, ne)[op - 0x32](left, right):
                    pc = i + signed(b, 16)
            elif 0x90 <= op <= 0x92:
                r[a] = signed((add, sub, mul)[op - 0x90](r[b & 255], r[b >> 8]))
            elif op in (0x6e, 0x70, 0x71, 0x74, 0x76, 0x77):
                packed = code[i + 2]
                words = (r[packed:packed + a] if op >= 0x74 else
                         [r[((packed | x << 16) >> (4 * j)) & 15] for j in range(y)])
                owner, target = self.methods[b]
                if owner == self.owner:
                    s.edges[name, target] += 1
                    s.calls[target] += 1
                    if name == APPLY:
                        s.targets[target] += 1
                    result = self._call(target, words, s)
                else:
                    result = self._external(owner, target, words, s)
            else:
                raise ValueError(f"{name} at {i}: unsupported opcode {op:02x}")

    def _external(self, owner, method, words, s):
        first = words[0]
        if owner == "Ljava/lang/StringBuilder;":
            if method == "<init>" and len(words)==1:
                return
            if method == "appendCodePoint":
                first.append(chr(words[1]))
                return first
            if method == "toString":
                return "".join(first)
        if owner == TEXT and method == "concat":
            return first + words[1]
        if owner == "Ljava/lang/Object;" and method == "toString" and isinstance(first, Number):
            return str(first.value)
        if owner == BIG and method == "signum":
            return (first.value > 0) - (first.value < 0)
        if owner == NODE:
            if method == "<init>":
                if len(words) == 2:
                    s.copies += 1
                    s.copied_slots += len(words[1])
                    first.extend(words[1])
                return
            if method == "size":
                return len(first)
            if method == "add":
                first.append(words[1])
                return 1
            if method in ("get", "remove") and words[1] >= 0:
                return first[words[1]] if method == "get" else first.pop(words[1])
        if owner in (BIG, INT):
            if method == "valueOf":
                return Number(first, owner)
            if method == "<init>":
                first.value = int(words[1])
                return
            n = first.value
            if method == "bitLength":
                return (n if n >= 0 else ~n).bit_length()
            if method in ("longValue", "intValue"):
                return signed(n, 64 if method == "longValue" else 32)
            if method in ("shiftLeft", "shiftRight"):
                return Number(n << words[1] if method == "shiftLeft" else n >> words[1])
            if method == "compareTo":
                return int(n > words[1].value) - int(n < words[1].value)
            if method in ("add", "subtract", "multiply"):
                return Number({"add": add, "subtract": sub, "multiply": mul}[method](n, words[1].value))
        if method == "equals" and owner in (TEXT, "Ljava/lang/Object;", BIG, INT):
            other = words[1]
            same = first == other
            if isinstance(first, str):
                s.comparisons += 1
                if first in self.code and isinstance(other, str) and other in self.code:
                    s.tested.append(other)
                    s.matches += same
                    s.misses += not same
                    if same:
                        s.matched[first] += 1
            return int(same)
        if owner == "Ljava/lang/Character;" and method == "charCount":
            return 1 + int(first >= 0x10000)
        if owner == TEXT and method in ("length", "codePointBefore", "codePointAt"):
            units = first.encode("utf-16-le")
            if method == "length":
                return len(units) // 2
            j = words[1] * 2
            if method == "codePointBefore":
                j -= 2
                if j >= 2 and 0xdc <= units[j + 1] < 0xe0 and 0xd8 <= units[j - 1] < 0xdc:
                    j -= 2
            if j < 0 or j >= len(units):
                raise IndexError(j)
            return ord(units[j:j + 4].decode("utf-16-le", "surrogatepass")[0])
        raise ValueError(f"unsupported call {owner}->{method}")
