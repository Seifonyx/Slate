"""Counts words, pairs and triples in Tatoeba's English sentences, once, into downloads/counts.pickle.

  python -X utf8 -I tools/count_pairs.py

The .bz2 is many independent streams or one: it is unpacked once, then counted by several processes.
"""
import bz2, collections, multiprocessing as mp, os, pickle, re, sys

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORD = re.compile(r"[a-z]+(?:'[a-z]+)*|[.!?,;:]")
# Tatoeba's sentences are full of these two people. Everyone else's messages aren't.
SKIP = {"tom", "mary", "tom's", "mary's"}


def count(lines):
    uni, bi, tri = collections.Counter(), collections.Counter(), collections.Counter()
    for line in lines:
        row = ["<s>"]
        for w in WORD.findall(line.lower().replace("\u2019", "'")):
            if w in ".!?,;:":
                w = "<s>" if w in ".!?" else None
            elif w in SKIP:
                w = None
            row.append(w)
            if w is None or w == "<s>":
                continue
            uni[w] += 1
            if row[-2]:
                bi[row[-2], w] += 1
                if len(row) > 2 and row[-3] and row[-2] != "<s>":
                    tri[row[-3], row[-2], w] += 1
    return uni, bi, tri


def main():
    src = os.path.join(HERE, "downloads", "tatoeba", "eng_sentences.tsv.bz2")
    with bz2.open(src, "rt", encoding="utf8") as f:
        lines = [l.rstrip("\n").split("\t", 2)[2] for l in f]
    # every 200th sentence is kept out of the counts, for the tests
    held = lines[::200]
    lines = [l for i, l in enumerate(lines) if i % 200]
    n = min(6, os.cpu_count() or 2)
    parts = [lines[i::n] for i in range(n)]
    uni, bi, tri = collections.Counter(), collections.Counter(), collections.Counter()
    with mp.Pool(n) as pool:
        for u, b, t in pool.imap_unordered(count, parts):
            uni.update(u); bi.update(b); tri.update(t)
    bi = {k: v for k, v in bi.items() if v >= 3}
    tri = {k: v for k, v in tri.items() if v >= 5}
    with open(os.path.join(HERE, "downloads", "counts.pickle"), "wb") as f:
        pickle.dump({"uni": dict(uni), "bi": bi, "tri": tri, "held": held}, f)
    print(len(lines), "sentences,", len(uni), "words,", len(bi), "pairs,", len(tri), "triples,", len(held), "kept out")


if __name__ == "__main__":
    main()
