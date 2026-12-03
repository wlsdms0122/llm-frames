#!/usr/bin/env python3
"""Checks the folder structure of the package's sources.

    python3 Scripts/check-structure.py [Sources]

Three rules, each printed with what breaks it, and the exit status is 1 where any does:

  folders  A folder is a group, which holds folders alone, or a module, which holds files and at most `Model`, with at
           most `Model/Extension` in it.
  tiers    In a target that has them, a file in `Core`, `Module`, `Service` or `Feature` names no type a later one
           declares.
  cycles   Sibling modules do not name each other's types in a cycle, of two or of more.

A type belongs to the file named after it, so a reference is a file that names that type outside a comment. A member an
extension adds is not seen.
"""
import collections
import os
import re
import sys

TIERS = ["Core", "Module", "Service", "Feature"]
DECLARATION = re.compile(r"\b(?:struct|enum|class|protocol|actor|typealias)\s+([A-Z]\w*)")
NAME = re.compile(r"\b[A-Z]\w*\b")


def swift_files(folder):
    for path, _, names in os.walk(folder):
        for name in sorted(names):
            if name.endswith(".swift"):
                yield os.path.join(path, name)


def code(path):
    with open(path) as file:
        return re.sub(r"//.*", "", file.read())


def owners(folder, key):
    """The type each file named after one declares, by `key` of the file's path."""
    found = {}
    for path in swift_files(folder):
        name = os.path.basename(path)[:-len(".swift")]
        if "+" not in name and name in DECLARATION.findall(code(path)):
            found[name] = key(path)
    return found


def check_folders(root):
    problems = []
    for path, folders, names in os.walk(root):
        files = [name for name in names if name.endswith(".swift")]
        relative = os.path.relpath(path, root)
        parts = relative.split(os.sep)
        if not files or relative == ".":
            continue
        if parts[-1] == "Extension" and len(parts) > 1 and parts[-2] == "Model":
            allowed = []
        elif parts[-1] == "Model":
            allowed = ["Extension"]
        else:
            allowed = ["Model"]
        modules = [folder for folder in folders if any(swift_files(os.path.join(path, folder)))]
        extra = sorted(set(modules) - set(allowed))
        if extra:
            problems.append(f"{relative}: holds files beside {', '.join(extra)}")
    return problems


def check_tiers(target):
    if not all(os.path.isdir(os.path.join(target, tier)) for tier in TIERS[:1]):
        return []

    def tier(path):
        return os.path.relpath(path, target).split(os.sep)[0]

    owner = owners(target, tier)
    problems = []
    for path in swift_files(target):
        own = tier(path)
        if own not in TIERS:
            continue
        for name in sorted(set(NAME.findall(code(path)))):
            other = owner.get(name)
            if other in TIERS and TIERS.index(other) > TIERS.index(own):
                problems.append(f"{os.path.relpath(path, target)}: names {name} of {other}")
    return problems


def components(nodes, edges):
    """The strongly connected components of more than one node, each sorted."""
    index, low, stack, stacked, found = {}, {}, [], set(), []

    def visit(node):
        index[node] = low[node] = len(index)
        stack.append(node)
        stacked.add(node)
        for other in sorted(edges.get(node, ())):
            if other not in index:
                visit(other)
                low[node] = min(low[node], low[other])
            elif other in stacked:
                low[node] = min(low[node], index[other])
        if low[node] == index[node]:
            component = []
            while True:
                other = stack.pop()
                stacked.discard(other)
                component.append(other)
                if other == node:
                    break
            if len(component) > 1:
                found.append(sorted(component))

    for node in sorted(nodes):
        if node not in index:
            visit(node)
    return sorted(found)


def check_cycles(root):
    problems = []
    for group, folders, names in os.walk(root):
        if any(name.endswith(".swift") for name in names) or len(folders) < 2:
            continue

        def module(path):
            return os.path.relpath(path, group).split(os.sep)[0]

        owner = owners(group, module)
        uses = collections.defaultdict(lambda: collections.defaultdict(set))
        for path in swift_files(group):
            own = module(path)
            for name in set(NAME.findall(code(path))):
                other = owner.get(name)
                if other and other != own:
                    uses[own][other].add(name)
        for component in components(uses, uses):
            links = [
                f"{first} names {', '.join(sorted(uses[first][second]))} of {second}"
                for first in component
                for second in component
                if uses[first].get(second)
            ]
            problems.append(f"{os.path.relpath(group, root)}: {', '.join(component)}\n    " + "\n    ".join(links))
    return problems


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "Sources"
    targets = [os.path.join(root, name) for name in sorted(os.listdir(root))]
    checks = [
        ("folders", check_folders(root)),
        ("tiers", [problem for target in targets for problem in check_tiers(target)]),
        ("cycles", check_cycles(root)),
    ]
    for name, problems in checks:
        print(f"{name}: {len(problems)}")
        for problem in problems:
            print(f"  {problem}")
    sys.exit(1 if any(problems for _, problems in checks) else 0)


if __name__ == "__main__":
    main()
