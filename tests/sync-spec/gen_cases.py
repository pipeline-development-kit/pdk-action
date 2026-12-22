"""Generates the sync-spec property-test cases from a fixed seed.

Usage: python3 gen_cases.py SEED COUNT
Prints COUNT random cases and then the near misses, one per line:
  <version-choice> <sha-choice> <tarball-choice> <random 64-hex>
Python's seeded random.Random gives the same sequence on every platform, unlike
awk's srand/rand (BSD awk, gawk and mawk differ), so local runs and CI check the
same cases (ADR 010).
"""

import random
import sys


def main(seed, count):
    rng = random.Random(seed)
    hexes = "0123456789abcdef"
    hex_value = ""
    for _ in range(count):
        hex_value = "".join(rng.choice(hexes) for _ in range(64))
        # Bias towards the valid choice (0) for sha and tarball so both outcomes are common.
        v = rng.randrange(5)
        s = rng.randrange(8)
        s = 0 if s < 3 else s - 2
        t = rng.randrange(6)
        t = 0 if t < 3 else t - 2
        print(v, s, t, hex_value)
    # Near misses: every invalid choice once with the other two valid, so each
    # rejection path is exercised whatever the seed produces.
    for v in range(2, 5):
        print(v, 0, 0, hex_value)
    for s in range(1, 6):
        print(0, s, 0, hex_value)
    for t in range(1, 4):
        print(0, 0, t, hex_value)


if __name__ == "__main__":
    main(int(sys.argv[1]), int(sys.argv[2]))
