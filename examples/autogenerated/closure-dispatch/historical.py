"""Replay just the archived checked split_field_chars, not application startup."""
from concurrent.futures import ProcessPoolExecutor
from csv import writer
from hashlib import sha256
from pathlib import Path
import sys
from trace_dex import APPLY, Dex, Number

OLD = "dfe0436d28f7a686d366320b3c8201a01f7f8b998718b9846e94e7a8864755a2"
NIL, CONS = "_builtin.NIL", "_builtin.CONS"
JUST, NOTHING = "_builtin.JUST", "_builtin.NOTHING"


def load(path):
    global dex
    if sha256(path.read_bytes()).hexdigest() != OLD:
        raise ValueError("expected the historical chordreader-pitch.dex")
    dex = Dex(path)
    if len(dex.order) != 180 or dex.order[137] != "__idricManaged364":
        raise ValueError("historical dispatcher mismatch")


def characters(string):
    tail = [NIL]
    for c in reversed(string):
        tail = [CONS, Number(ord(c)), tail]
    return tail


def check_list(node, text):
    for c in text:
        if len(node) != 3 or node[0] != CONS or node[1] != Number(ord(c)):
            raise ValueError("wrong field content")
        node = node[2]
    if node != [NIL]:
        raise ValueError("extra characters")


def split(count, text):
    result, stats = dex.run("__idricManaged363", Number(count), characters(text))
    if count > len(text):
        if result != [NOTHING] or stats.matches or stats.misses:
            raise ValueError("wrong truncation behavior")
    else:
        if len(result) != 2 or result[0] != JUST or len(result[1]) != 3 or result[1][0] != CONS:
            raise ValueError("expected Just (prefix, remainder)")
        check_list(result[1][1], text[:count])
        check_list(result[1][2], text[count:])
        if stats.tested != dex.order[:138] * count or stats.matches != count:
            raise ValueError("unexpected lookup sequence")
    return stats


def chart(song):
    # Body from dilapidated-shed/tablature a6d8acd81c0bc3f29e3138768d1abd538c6d57d4,
    # perf/import.lua source(i). Headers, group framing and app work excluded.
    text = "".join(f"C G Am F\r\nStudy {song} 🎵 [G] café {verse}.\r\n"
                   for verse in range(1, 41))
    stats = split(len(text), text)
    return [song, len(text), stats.misses, stats.matches, stats.copies,
            stats.copied_slots, stats.allocations, stats.nodes, stats.instructions,
            stats.executed[APPLY], sha256(text.encode()).hexdigest()]


if __name__ == "__main__":
    path = Path(sys.argv[1])
    load(path)
    for count, text in [(0, "tail"), (3, "A𝄞B1:C"), (4, "AB")]:
        split(count, text)
    output = writer(sys.stdout, delimiter="\t", lineterminator="\n")
    output.writerow("song scalars misses hits copies slots new_instances nodes "
                    "instructions apply_instructions input_sha256".split())
    with ProcessPoolExecutor(max_workers=5, initializer=load, initargs=(path,)) as pool:
        for row in pool.map(chart, range(1, 561)):
            output.writerow(row)
            sys.stdout.flush()
