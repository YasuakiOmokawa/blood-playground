import collections
import json
import re
import sys

out, seeds = sys.argv[1], int(sys.argv[2])
smallest = {
    'reverse': [0, 1],
    'lengthlist': [900],
    'distinct': [0, 1, 2],
    'nestedlists': [[0] * 11],
    'diff_zero': [10, 10],
    'diff_small': [10, 6],
    'coupling': [1, 0],
    'deletion': [[0, 0], 0],
    'large_union': [[0, 1, 2, 3, 4]],
}
tools = [
    ('Blood (256 replays)', 'shrinking-blood-256.tsv', True),
    ('Blood (4096 replays)', 'shrinking-blood-4096.tsv', True),
    ('fast-check', 'shrinking-fast-check.tsv', False),
    ('Hypothesis', 'shrinking-hypothesis.tsv', False),
]


def size(value):
    return 1 + (sum(size(item) for item in value) if isinstance(value, list) else value)


def load(path, from_blood):
    rows = collections.defaultdict(list)
    for line in open(path):
        fields = line.rstrip('\n').split('\t')
        if len(fields) < 3:
            continue
        if fields[2] != 'found':
            rows[fields[0]].append(None)
        elif from_blood:
            rows[fields[0]].append(json.loads(re.search(r'trace: v=(.*?); seed', fields[6]).group(1)))
        else:
            rows[fields[0]].append(json.loads(fields[4]))
    return rows


results = {name: load(f'{out}/{file}', from_blood) for name, file, from_blood in tools}
totals = collections.Counter()
print('subject\t' + '\t'.join(name for name, _, _ in tools))
for subject, least in smallest.items():
    cells = []
    for name, _, _ in tools:
        found = [value for value in results[name][subject] if value is not None]
        minimal = sum(1 for value in found if value == least)
        totals[name] += minimal
        median = sorted(size(value) for value in found)[len(found) // 2] if found else '-'
        cells.append(f'minimal {minimal}/{len(results[name][subject])}, found {len(found)}, median size {median} (least {size(least)})')
    print(subject + '\t' + '\t'.join(cells))
print('total\t' + '\t'.join(f'{totals[name]}/{len(smallest) * seeds}' for name, _, _ in tools))
