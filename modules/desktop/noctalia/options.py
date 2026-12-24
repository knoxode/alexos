#!/usr/bin/env python3
"""Lists every Noctalia setting with its type, default, allowed values and
description, as JSON for _settings-type.nix, which runs it at build time.

  options.py <noctalia package> <noctalia source> <output>

Names, types and defaults come from `noctalia config export full`, allowed values
from its source and checked with `noctalia config validate`, descriptions from the
strings of its settings window and its manual.
"""

import collections
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import tomllib

noctalia, source = sys.argv[1] + "/bin/noctalia", pathlib.Path(sys.argv[2])
output = pathlib.Path(sys.argv[3])


def toml(value):
    if isinstance(value, dict):
        return "{" + ", ".join(f"{json.dumps(k)} = {toml(v)}" for k, v in value.items()) + "}"
    if isinstance(value, list):
        return "[" + ", ".join(map(toml, value)) + "]"
    return json.dumps(value)


def run(settings, *command):
    with tempfile.TemporaryDirectory() as home:
        config = pathlib.Path(home, "noctalia/config.toml")
        config.parent.mkdir()
        config.write_text("".join(f"{json.dumps(k)} = {toml(v)}\n" for k, v in settings.items()))
        env = {"HOME": home, "NOCTALIA_CONFIG_HOME": home, "PATH": os.environ["PATH"]}
        return subprocess.run([noctalia, "config", *command], env=env, capture_output=True, text=True)


def nested(path, value):
    for key in reversed(path):
        value = {key: value}
    return value


def rejects(path, value):
    """Whether Noctalia knows a fixed list of values for the setting, without this one."""
    result = run(nested(path, value), "validate")
    return re.search(r"unknown value|expected \w+(, | or |\|)", result.stdout + result.stderr) is not None


def leaves(table, path=()):
    for key, value in table.items():
        if isinstance(value, dict) and value:
            yield from leaves(value, (*path, key))
        else:
            yield (*path, key), value


# Text as it reads in an editor popup.
def plain(text):
    text = re.sub(r"\[([^]]+)\]\([^)]*\)", r"\1", text)
    return re.sub(r"\s+", " ", text.replace("\\|", "|")).strip()


def manual_tables(page):
    """Rows of a manual page's setting tables: name, type if given, default, description."""
    header = None
    for line in page.read_text().splitlines():
        cells = [cell.strip() for cell in re.split(r"(?<!\\)\|", line)[1:-1]]
        if len(cells) < 2:
            header = None
        elif header is None:
            header = [cell.lower() for cell in cells]
        elif not set(cells[0]) <= set("-: ") and re.fullmatch(r"`[\w.-]+`", cells[0]):
            row = dict(zip(header, cells))
            yield cells[0].strip("`"), row.get("type"), row.get("default", "").strip("`"), plain(cells[-1])


strings = json.loads((source / "assets/translations/en.json").read_text())
code = {file: file.read_text() for file in sorted((source / "src").rglob("*.cpp"))}
header = (source / "src/config/config_types.h").read_text()

# Descriptions from the settings window: the string's name, then the setting's path.
descriptions = {}
for file, text in code.items():
    if not file.name.startswith("settings_registry_"):
        continue
    pattern = r'"(settings\.schema\.[\w.-]+\.description)"\)?,\s*(?:path\("(\w+)"\)|\{((?:"[\w-]+"(?:, )?)+)\})'
    for name, bar_key, path in re.findall(pattern, text):
        root = ("dock",) if file.stem.endswith("_dock") else ("bar", "default")
        path = (*root, bar_key) if bar_key else tuple(re.findall(r'"([\w-]+)"', path))
        text_ = strings
        for part in name.split("."):
            text_ = text_.get(part, {}) if isinstance(text_, dict) else {}
        if isinstance(text_, str):
            descriptions.setdefault(path, text_)

manual = source / "docs/user"
by_name = collections.defaultdict(set)
for page in manual.rglob("*.mdx"):
    if "plugins" not in page.parts and page.parent.name != "widgets":
        for name, _, _, text in manual_tables(page):
            by_name[name].add(text)
for name, _, _, text in manual_tables(manual / "bar/index.mdx"):
    descriptions.setdefault(("bar", "default", name), text)

# Allowed values: which table of the source a setting is read with.
tables = {
    name: re.findall(r'\{[\w:]+, "([^"]+)"', body)
    for name, body in re.findall(r"EnumOption<[\w:]+> (k\w+)\[\] = \{(.*?)\n\};", header, re.S)
}
values = collections.defaultdict(set)
for text in code.values():
    for name, table in re.findall(r'enumField\(\s*[\w:&]+,\s*"(\w+)",\s*(k\w+)', text):
        if table in tables:
            values[name].add(tuple(tables[table]))

defaults = tomllib.loads(run({}, "export", "full").stdout)
del defaults["widget"]  # examples; the real ones are below


def option(path, value):
    result = {"default": value}
    if isinstance(value, bool):
        result["type"] = "bool"
    elif isinstance(value, int):
        result["type"] = "int"
    elif isinstance(value, float):
        result["type"] = "number"
        result["default"] = float(f"{value:.7g}")  # written with 32-bit precision
    elif isinstance(value, str):
        result["type"] = "string"
        if rejects(path, "no such value"):
            allowed = [v for v in values[path[-1]] if value in v and not any(rejects(path, x) for x in v)]
            if len(allowed) == 1:
                result |= {"type": "enum", "values": list(allowed[0])}
    elif isinstance(value, list):
        result["type"] = "list" if any(not isinstance(x, str) for x in value) else "strings"
        if not value:
            result["type"] = "list"
    else:
        result["type"] = "attrs"
    text = descriptions.get(path)
    if not text and len(by_name[path[-1]]) == 1:
        text = next(iter(by_name[path[-1]]))
    if text:
        result["description"] = text
    return result


options = {".".join(path): option(path, value) for path, value in leaves(defaults)}

# Bar widgets: every type has a page in the manual.
types = {"bool": "bool", "int": "int", "float": "number", "string": "string", "array of string": "strings", "number": "number", "color": "string"}
shared = list(manual_tables(manual / "bar/widgets/index.mdx"))
# Those every widget has are only in the source.
kinds = {"bool": "bool", "double": "number", "optionalDouble": "number", "int": "int", "stringMap": "attrs"}
common = {
    name: {"type": "int" if name == "font_weight" else kinds.get(kind, "string")}
    for kind, name in re.findall(
        r'\b(bool|double|optionalDouble|int|color|select|stringMap|base)Spec\(\s*"(\w+)"',
        code[source / "src/shell/settings/widget_settings_registry.cpp"]
        .split("commonWidgetSettingSpecs(")[1]
        .split("return {")[0],
    )
}
for name, entry in common.items():
    text = strings["settings"]["widgets"]["settings"].get(name.replace("_", "-"), {}).get("description")
    if text:
        entry["description"] = text
for page in sorted((manual / "bar/widgets").glob("*.mdx")):
    widget = re.search(r"^title: (\w[\w-]*)$", page.read_text(), re.M)
    if page.stem == "index" or not widget:
        continue
    for name, entry in {"type": {"type": "string", "description": "Kind of widget"}, **common}.items():
        options[f"widget.{widget[1]}.{name}"] = entry
    for name, type_, default, text in [*shared, *manual_tables(page)]:
        if type_ is None:
            continue
        options[f"widget.{widget[1]}.{name}"] = {
            "type": types.get(type_, "attrs"),
            "defaultText": default,
            "description": text,
        }

lines = (f"  {json.dumps(k)}: {json.dumps(v, ensure_ascii=False, sort_keys=True)}" for k, v in sorted(options.items()))
output.write_text("{\n" + ",\n".join(lines) + "\n}\n")
print(f"{len(options)} settings, {sum('description' in o for o in options.values())} described")
