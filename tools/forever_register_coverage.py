"""Find impossible truth-test outcomes in the compiled Lua 5.1 VM graph."""

from collections import deque
from dataclasses import dataclass
import math
from pathlib import Path
from struct import unpack


OPCODES = (
    "MOVE LOADK LOADBOOL LOADNIL GETUPVAL GETGLOBAL GETTABLE SETGLOBAL SETUPVAL SETTABLE NEWTABLE SELF "
    "ADD SUB MUL DIV MOD POW UNM NOT LEN CONCAT JMP EQ LT LE TEST TESTSET CALL TAILCALL RETURN FORLOOP "
    "FORPREP TFORLOOP SETLIST CLOSE CLOSURE VARARG BBLSTATEMENT BBLCONSTANT"
).split()
PRIMITIVES = (("nil", None), ("boolean", False), ("boolean", True))
TESTS = {"TEST", "TESTSET"}
CONDITIONS = TESTS | {"EQ"}
UNCHANGED = {"SETGLOBAL", "SETUPVAL", "SETTABLE", "JMP", "LT", "LE", "RETURN", "CLOSE",
             "BBLSTATEMENT", "BBLCONSTANT"}
UNKNOWN_TARGET = {"GETUPVAL", "GETGLOBAL", "GETTABLE", "ADD", "SUB", "MUL", "DIV", "MOD", "POW", "UNM", "LEN"}


def fields(word):
    return OPCODES[word & 63], (word >> 6) & 255, (word >> 23) & 511, (word >> 14) & 511


@dataclass(frozen=True)
class Function:
    registers: int
    words: tuple[int, ...]
    constants: tuple[tuple, ...]
    captured: frozenset[int]
    lines: tuple[int, ...]
    children: tuple
    nups: int


def bytecode(path: Path):
    """Read the dumped chunk emitted by the exact instrumented compiler."""
    with path.open("rb") as stream:
        def read(count):
            result = stream.read(count)
            if len(result) != count:
                raise ValueError("Truncated Lua chunk")
            return result

        header = read(12)
        if (header[:6] != b"\x1bLua\x51\x00" or header[6] not in (0, 1) or header[7] != 4
                or header[9:12] != b"\x04\x08\x00"):
            raise ValueError("Unsupported Lua 5.1 chunk representation")
        endian = "<" if header[6] else ">"
        order = "little" if header[6] else "big"

        def integer(size=4):
            return int.from_bytes(read(size), order)

        def words():
            count = integer()
            return unpack(f"{endian}{count}I", read(4 * count))

        def string():
            length = integer(header[8])
            if not length:
                return None
            data = read(length)
            if data[-1] != 0:
                raise ValueError("Lua string lacks its terminator")
            return data[:-1]

        def prototype():
            string()
            read(8)
            nups, _, _, registers = read(4)
            instructions = words()
            constants = []
            for _ in range(integer()):
                tag = integer(1)
                if tag == 0:
                    constants.append(PRIMITIVES[0])
                elif tag == 1:
                    constants.append(PRIMITIVES[2 if integer(1) else 1])
                elif tag == 3:
                    number, = unpack(f"{endian}d", read(8))
                    if math.isnan(number):
                        raise ValueError("The proof domain does not represent literal NaN")
                    constants.append(("number", number))
                elif tag == 4:
                    constants.append(("string", string()))
                else:
                    raise ValueError(f"Unsupported Lua 5.1 constant tag {tag}")
            children = tuple(prototype() for _ in range(integer()))
            lines = words()
            for _ in range(integer()):
                string()
                read(8)
            for _ in range(integer()):
                string()
            captured = set()
            pc = 0
            while pc < len(instructions):
                opcode, _, _, c = fields(instructions[pc])
                if opcode == "CLOSURE":
                    index = instructions[pc] >> 14
                    for _ in range(children[index].nups):
                        pc += 1
                        binding, _, b, _ = fields(instructions[pc])
                        if binding == "MOVE":
                            captured.add(b)
                        elif binding != "GETUPVAL":
                            raise ValueError("Unexpected closure binding")
                elif opcode == "SETLIST" and c == 0:
                    pc += 1
                pc += 1
            if len(lines) != len(instructions):
                raise ValueError("The chunk lacks line information for each instruction")
            return Function(registers, instructions, tuple(constants), frozenset(captured), lines, children, nups)

        root = prototype()
        if stream.read(1):
            raise ValueError("Unexpected data after the Lua prototype tree")
    return root


def prototypes(root):
    yield root
    for child in root.children:
        yield from prototypes(child)


class Domain:
    def __init__(self, constants):
        atoms = dict.fromkeys((*PRIMITIVES, *constants))
        masks = {value: 1 << index for index, value in enumerate(atoms)}
        self.constants = tuple(masks[value] for value in constants)
        self.nil, self.false, self.true = (masks[value] for value in PRIMITIVES)
        self.falsey = self.nil | self.false
        # All remaining values are truthy. This includes every table and
        # userdata, so equality within this category stays conservative.
        self.other = 1 << len(atoms)
        self.unknown = (self.other << 1) - 1
        self.truthy = self.unknown ^ self.falsey

    def literal(self, value):
        return value != self.other and value.bit_count() == 1

    def read_operand(self, state, operand):
        return self.constants[operand - 256] if operand >= 256 else state[operand]


def transfer(function, domain, pc, state, outcome):
    word = function.words[pc]
    opcode, a, b, c = fields(word)
    updated = list(state)
    if opcode in TESTS:
        register = a if opcode == "TEST" else b
        required = domain.truthy if outcome == c else domain.falsey
        possible = state[register] & required
        if not possible:
            return None
        updated[register] = possible
        if opcode == "TESTSET" and outcome == 1:
            updated[a] = possible
    elif opcode == "EQ":
        left, right = (domain.read_operand(state, operand) for operand in (b, c))
        if outcome == a:
            left = right = left & right
        elif domain.literal(left):
            right &= ~left
        elif domain.literal(right):
            left &= ~right
        if not left or not right:
            return None
        if b < 256:
            updated[b] = left
        if c < 256:
            updated[c] = right
    elif opcode == "MOVE":
        updated[a] = state[b]
    elif opcode == "LOADK":
        updated[a] = domain.constants[word >> 14]
    elif opcode == "LOADBOOL":
        updated[a] = domain.true if b else domain.false
    elif opcode == "LOADNIL":
        updated[a:b + 1] = [domain.nil] * (b + 1 - a)
    elif opcode in {"NEWTABLE", "CLOSURE"}:
        updated[a] = domain.other
    elif opcode == "NOT":
        updated[a] = (domain.true if state[b] & domain.falsey else 0) | (
            domain.false if state[b] & domain.truthy else 0)
    elif opcode == "SELF":
        updated[a + 1] = state[b]
        updated[a] = domain.unknown
    elif opcode in UNKNOWN_TARGET:
        updated[a] = domain.unknown
    elif opcode in {"CALL", "TAILCALL", "VARARG", "FORLOOP", "FORPREP", "TFORLOOP", "SETLIST"}:
        # Callable frames and open results can use register temporaries above
        # their base. Discard the entire affected suffix conservatively.
        start = a + (2 if opcode == "TFORLOOP" else 1 if opcode == "SETLIST" else 0)
        updated[start:] = [domain.unknown] * (len(state) - start)
    elif opcode == "CONCAT":
        updated[b:c + 1] = [domain.unknown] * (c + 1 - b)
        updated[a] = domain.unknown
    elif opcode not in UNCHANGED:
        raise ValueError(f"Unreviewed Lua register transfer for {opcode}")
    # Closed-over registers can change through native or Lua callbacks and
    # resumed coroutines. They never carry a private register fact here.
    for register in function.captured:
        updated[register] = domain.unknown
    return tuple(updated)


def truth_guards(function, graph):
    if set(graph) - set(range(len(function.words))) or 0 not in graph:
        raise ValueError("Unknown instruction addresses in the graph")
    for pc, (opcode, first, second) in graph.items():
        if fields(function.words[pc])[0] != opcode:
            raise ValueError(f"Compiler dump disagrees with graph at pc {pc}")
        if opcode in CONDITIONS:
            jump = function.words[pc + 1]
            if (fields(jump)[0] != "JMP" or (first, second) != (pc + 2, pc + 2 + (jump >> 14) - 131071)):
                raise ValueError(f"Truth-test successors disagree with Lua 5.1 jump at pc {pc}")
    domain = Domain(function.constants)
    states = {0: (domain.unknown,) * function.registers}
    pending = deque([0])
    queued = {0}
    while pending:
        pc = pending.popleft()
        queued.remove(pc)
        for direction, next_pc in enumerate(graph[pc][1:]):
            if next_pc < 0:
                continue
            updated = transfer(function, domain, pc, states[pc], direction)
            if updated is None:
                continue
            if next_pc in states:
                updated = tuple(old | new for old, new in zip(states[next_pc], updated, strict=True))
            if states.get(next_pc) != updated:
                states[next_pc] = updated
                if next_pc not in queued:
                    queued.add(next_pc)
                    pending.append(next_pc)
    result = []
    for pc, state in states.items():
        opcode, a, b, c = fields(function.words[pc])
        if opcode not in CONDITIONS:
            continue
        operands = [a] if opcode == "TEST" else [b] if opcode == "TESTSET" else [b, c]
        for excluded in range(2):
            if transfer(function, domain, pc, state, excluded) is None:
                result.append((pc, opcode, operands, excluded))
    return result


def guard_proofs(directory, members, edges, coverage):
    """Check the exact compiler dump and measured branch masks at each proof site."""
    sites = {site[:3]: site for site in coverage if site[0] in members and site[4] in CONDITIONS}
    compiled = {}
    for member in members:
        root = bytecode(directory / (member + ".luac"))
        compiled.update({(member, index): function for index, function in enumerate(prototypes(root), 1)})
    if compiled.keys() != {address for address in edges if address[0] in members}:
        raise ValueError("The compiled register analysis disagrees with the measured prototype inventory")
    proofs, contradictions = {}, []
    for address, function in compiled.items():
        try:
            proven = truth_guards(function, edges[address])
        except ValueError as error:
            raise ValueError(f"{address[0]} prototype {address[1]}: {error}") from error
        for pc, opcode, operands, excluded in proven:
            site = sites.get((*address, pc))
            if site != (*address, pc, function.lines[pc], opcode, -1):
                raise ValueError(f"The compiled register proof disagrees with a measured condition at {address}/{pc}")
            evidence = {"module": address[0], "prototype": address[1], "pc": pc, "line": site[3],
                        "opcode": opcode, "operands": operands, "excluded": excluded, "hit_mask": coverage[site]}
            if coverage[site] & (1 << excluded):
                contradictions.append(evidence)
            else:
                proofs[site] = evidence
    return proofs, contradictions
