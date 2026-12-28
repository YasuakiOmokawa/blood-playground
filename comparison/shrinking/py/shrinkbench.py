import json, random, sys
from hypothesis import HealthCheck, find, settings, strategies as st
from hypothesis.errors import NoSuchExample

integer = st.integers(0, 1000)
ints = st.lists(integer, max_size=32)
lists = st.lists(st.lists(integer, max_size=16), max_size=16)
pair = st.tuples(st.integers(0, 100), st.integers(0, 100))


@st.composite
def length_then_list(draw):
    n = draw(st.integers(1, 100))
    return [draw(integer) for _ in range(n)]


@st.composite
def list_and_member(draw):
    xs = draw(st.lists(integer, min_size=1, max_size=32))
    return [xs, xs[draw(st.integers(0, len(xs) - 1))]]


def deletion_holds(value):
    xs, x = value
    rest = list(xs)
    rest.remove(x)
    return x not in rest


subjects = {
    "reverse": (ints, lambda xs: xs == xs[::-1]),
    "lengthlist": (length_then_list(), lambda xs: max(xs) < 900),
    "distinct": (ints, lambda xs: len(set(xs)) < 3),
    "nestedlists": (lists, lambda xss: sum(len(xs) for xs in xss) <= 10),
    "diff_zero": (pair, lambda p: p[0] < 10 or p[0] != p[1]),
    "diff_small": (pair, lambda p: p[0] < 10 or abs(p[0] - p[1]) < 1 or abs(p[0] - p[1]) > 4),
    "coupling": (
        st.lists(st.integers(0, 10), max_size=11).filter(lambda xs: all(x < len(xs) for x in xs)),
        lambda xs: all(j == i or xs[j] != i for i, j in enumerate(xs)),
    ),
    "deletion": (list_and_member(), deletion_holds),
    "large_union": (lists, lambda xss: len({x for xs in xss for x in xs}) < 5),
}

subject, seeds = sys.argv[1], int(sys.argv[2])
strategy, holds = subjects[subject]
quiet = settings(max_examples=1000, database=None, deadline=None, suppress_health_check=list(HealthCheck))
for k in range(1, seeds + 1):
    try:
        found = find(strategy, lambda value: not holds(value), settings=quiet, random=random.Random(k * 7919000))
        print(subject, k, "found", "-", json.dumps(found, separators=(",", ":")), sep="\t")
    except NoSuchExample:
        print(subject, k, "notfound", sep="\t")
