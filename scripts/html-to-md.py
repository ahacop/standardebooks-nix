import re
import sys
from pathlib import Path

from bs4 import BeautifulSoup, NavigableString, Tag

NUMBER = re.compile(r"^\d+(\.\d+)*$")
MARK = "\x00"
SITE = "https://standardebooks.org"
SPACE = r"[ \t\n\r\f\v]+"
ASCII_SPACE = " \t\n\r\f\v"


def manual_ref(href):
    m = re.match(r"^(?:/manual/[^/]+/\d+-[^#]*)?#(\d+(?:\.\d+)*)$", href)
    if m:
        return m.group(1)
    m = re.match(r"^/manual/[^/]+/(\d+)-[^#]*$", href)
    if m:
        return m.group(1)
    return None


def number_of(tag):
    value = tag.get("id", "")
    return value if NUMBER.match(value) else None


def code_span(text):
    text = re.sub(SPACE, " ", text)
    fence = "``" if "`" in text else "`"
    pad = " " if fence == "``" else ""
    return f"{fence}{pad}{text}{pad}{fence}"


def inline_one(child):
    if isinstance(child, NavigableString):
        return re.sub(SPACE, " ", str(child))
    if not isinstance(child, Tag):
        return ""
    name = child.name
    if name == "aside" and "number" in child.get("class", []):
        return ""
    if name == "a" and "heading-permalink" in child.get("class", []):
        return ""
    if name == "code":
        return code_span(child.get_text())
    if name in ("em", "i", "cite"):
        return f"*{inline(child).strip(ASCII_SPACE)}*"
    if name in ("strong", "b"):
        return f"**{inline(child).strip(ASCII_SPACE)}**"
    if name == "a":
        text = inline(child).strip(ASCII_SPACE)
        href = child.get("href", "")
        ref = manual_ref(href)
        if ref:
            return f"see {ref}" if text == ref else f"{text} (see {ref})"
        if href.startswith("/"):
            return f"[{text}]({SITE}{href})"
        if href:
            return f"[{text}]({href})"
        return text
    if name == "br":
        return " "
    return inline(child)


def inline(node):
    return re.sub(r" {2,}", " ", "".join(inline_one(child) for child in node.children))


def figure_lines(fig):
    classes = fig.get("class", [])
    lang = next((c for c in classes if c not in ("wrong", "corrected", "full")), "")
    code = fig.get_text().expandtabs(4).strip("\n")
    lines = []
    if "wrong" in classes:
        lines += ["Wrong:", ""]
    elif "corrected" in classes:
        lines += ["Corrected:", ""]
    lines.append(f"``` {lang}".rstrip())
    lines += [line.rstrip(ASCII_SPACE) for line in code.split("\n")]
    lines.append("```")
    return lines


def table_lines(table):
    rows = []
    for tr in table.find_all("tr"):
        cells = [inline(c).strip(ASCII_SPACE).replace("|", "\\|") for c in tr.find_all(["th", "td"])]
        rows.append(cells)
    if not rows:
        return []
    width = max(len(r) for r in rows)
    rows = [r + [""] * (width - len(r)) for r in rows]
    lines = ["| " + " | ".join(rows[0]) + " |", "|" + "---|" * width]
    lines += ["| " + " | ".join(r) + " |" for r in rows[1:]]
    return lines


def li_blocks(li):
    num = number_of(li)
    blocks = render_children(li)
    if not blocks:
        blocks = [[""]]
    first = blocks[0]
    prefix = "- " + (f"{MARK}{num}{MARK}{num} " if num else "")
    lines = [prefix + first[0]] + ["  " + line if line else "" for line in first[1:]]
    for block in blocks[1:]:
        lines.append("")
        lines += ["  " + line if line else "" for line in block]
    return lines


def terminal_lines(code):
    spans = code.find_all("span", recursive=False)
    if spans:
        lines = [span.get_text().expandtabs(4) for span in spans]
    else:
        lines = code.get_text().expandtabs(4).strip("\n").split("\n")
    return ["``` shell"] + [line.rstrip(ASCII_SPACE) for line in lines] + ["```"]


def render_children(node, skip=None):
    blocks = []
    pending = []

    def flush_text():
        text = "".join(pending).strip(ASCII_SPACE)
        pending.clear()
        if text:
            blocks.append([re.sub(r" {2,}", " ", text)])

    for child in node.children:
        if isinstance(child, NavigableString):
            pending.append(re.sub(SPACE, " ", str(child)))
            continue
        if not isinstance(child, Tag):
            continue
        name = child.name
        classes = child.get("class", [])
        if name == "aside" and "number" in classes:
            continue
        if name == "details" and child.get("id") == "toc":
            continue
        if name == "code" and "terminal" in classes:
            flush_text()
            blocks.append(terminal_lines(child))
            continue
        if name in ("code", "em", "i", "cite", "strong", "b", "a", "span", "br"):
            pending.append(inline_one(child))
            continue
        flush_text()
        if name == "p":
            text = inline(child).strip(ASCII_SPACE)
            if text and "warning" in classes:
                text = f"Warning: {text}"
            if text:
                blocks.append([text])
        elif name == "figure" and child.find("img") is not None and child.find("code") is None:
            for img in child.find_all("img"):
                blocks.append([f"[Image: {clean(img.get('alt', ''))}]"])
        elif name == "figure":
            blocks.append(figure_lines(child))
        elif name in ("ol", "ul"):
            for li in child.find_all("li", recursive=False):
                blocks.append(li_blocks(li))
        elif name == "section":
            blocks += section_blocks(child)
        elif name == "aside":
            label = classes[0].capitalize() if classes else "Note"
            inner = render_children(child)
            if inner and len(inner[0]) == 1:
                inner[0] = [f"{label}: {inner[0][0]}"]
            else:
                inner.insert(0, [f"{label}:"])
            blocks += inner
        elif name == "table":
            blocks.append(table_lines(child))
        elif name == "blockquote":
            for block in render_children(child):
                blocks.append(["> " + line if line else ">" for line in block])
        elif re.match(r"^h[1-6]$", name):
            if child is not skip:
                blocks.append([f"{'#' * int(name[1])} {inline(child).strip(ASCII_SPACE)}"])
        else:
            blocks += render_children(child)
    flush_text()
    return blocks


def section_blocks(section):
    heading = section.find(re.compile(r"^h[1-6]$"), recursive=False)
    blocks = []
    if heading is not None:
        num = number_of(section)
        level = int(heading.name[1])
        title = inline(heading).strip(ASCII_SPACE)
        mark = f"{MARK}{num}{MARK}" if num else ""
        blocks.append([f"{mark}{'#' * level} {num + ' ' if num else ''}{title}"])
    return blocks + render_children(section, skip=heading)


def clean(text):
    return re.sub(SPACE, " ", text).strip(ASCII_SPACE)


INLINE = ("code", "em", "i", "cite", "strong", "b", "a", "span", "br")


def own_parts(tag, text, examples, top):
    for child in tag.children:
        if isinstance(child, NavigableString):
            text.append(str(child))
            continue
        if not isinstance(child, Tag):
            continue
        if number_of(child):
            continue
        if child.name == "aside" and "number" in child.get("class", []):
            continue
        if child.name == "figure":
            for img in child.find_all("img"):
                text.append(f" [Image: {clean(img.get('alt', ''))}] ")
            for line in child.get_text().split("\n"):
                line = clean(line)
                if line:
                    examples.append(line)
            continue
        if top and re.match(r"^h[1-6]$", child.name):
            continue
        if child.name in INLINE:
            text.append(inline_one(child))
            continue
        text.append(" ")
        own_parts(child, text, examples, False)
        text.append(" ")


def own_content(tag):
    text, examples = [], []
    own_parts(tag, text, examples, True)
    return clean("".join(text)), "\x1f".join(examples)


def heading_of(section):
    heading = section.find(re.compile(r"^h[1-6]$"), recursive=False)
    title = clean(inline(heading)) if heading is not None else ""
    num = number_of(section)
    return f"{num} {title}" if num else title


def convert(php_path, md_path, rel):
    soup = BeautifulSoup(
        php_path.read_text(encoding="utf-8"),
        "html.parser",
        preserve_whitespace_tags=["pre", "textarea", "figure", "code"],
    )
    article = soup.find("article")
    lines = []
    for block in render_children(article):
        if lines:
            lines.append("")
        lines += block

    starts = {}
    out = []
    for number, line in enumerate(lines, 1):
        m = re.match(rf"^(\s*-?\s*){MARK}([\d.]+){MARK}(.*)$", line)
        if m:
            starts[m.group(2)] = number
            line = m.group(1) + m.group(3)
        out.append(line.rstrip(ASCII_SPACE))
    md_path.write_text("\n".join(out) + "\n", encoding="utf-8")

    rows = []
    for tag in article.find_all(attrs={"id": NUMBER}):
        num = tag["id"]
        text, examples = own_content(tag)
        if tag.name == "section":
            heading = heading_of(tag)
            text = clean(heading.split(" ", 1)[1] + (". " + text if text else ""))
        else:
            parent = tag.find_parent("section")
            heading = heading_of(parent) if parent is not None else ""
        row = [num, rel, str(starts.get(num, 0)), heading, text, examples]
        rows.append("\t".join(field.replace("\t", " ").replace("\n", " ") for field in row))
    return rows


def convert_page(html_path, md_path):
    soup = BeautifulSoup(
        html_path.read_text(encoding="utf-8"),
        "html.parser",
        preserve_whitespace_tags=["pre", "textarea", "figure", "code"],
    )
    article = soup.find("article") or soup.find("main")
    if article is None:
        print(f"Error: {html_path} has no <article> or <main> element.", file=sys.stderr)
        sys.exit(1)
    lines = []
    for block in render_children(article):
        if lines:
            lines.append("")
        lines += block
    md_text = "\n".join(line.rstrip(ASCII_SPACE) for line in lines) + "\n"
    md_path.write_text(md_text, encoding="utf-8")

    for toc in article.find_all("details", id="toc"):
        toc.decompose()
    lost = words_of(article.get_text(" ")) - words_of(md_text)
    if lost:
        print(f"Error: {md_path.name} lacks these words from {html_path.name}: {' '.join(sorted(lost)[:20])}", file=sys.stderr)
        sys.exit(1)


def main():
    if sys.argv[1] == "page":
        convert_page(Path(sys.argv[2]), Path(sys.argv[3]))
        return
    src, dest = Path(sys.argv[1]), Path(sys.argv[2])
    dest.mkdir(parents=True, exist_ok=True)
    rows = []
    pages = sorted(src.glob("[0-9]*-*.php"), key=lambda p: int(p.name.split("-")[0]))
    for php in pages:
        md = dest / (php.stem + ".md")
        rows += convert(php, md, f"manual/{md.name}")
    (dest / "rules.tsv").write_text("\n".join(rows) + "\n", encoding="utf-8")

    missing = missing_words(pages, dest, rows)
    if missing:
        print("Error: rules.tsv lacks these words from the markdown:", file=sys.stderr)
        for md, words in missing:
            print(f"  {md}: {' '.join(sorted(words)[:20])}", file=sys.stderr)
        sys.exit(1)


WORD = re.compile(r"[^\W\d_]{3,}")
LABELS = {"wrong", "corrected", "tip", "warning", "note", "see", "https", "standardebooks", "org"}


def words_of(text):
    return {w.lower() for w in WORD.findall(text.replace("*", ""))}


def missing_words(pages, dest, rows):
    indexed = {}
    for row in rows:
        fields = row.split("\t")
        indexed.setdefault(fields[1], set()).update(words_of(" ".join([fields[3], fields[4], fields[5]])))
    missing = []
    for php in pages:
        rel = f"manual/{php.stem}.md"
        text = (dest / (php.stem + ".md")).read_text(encoding="utf-8")
        text = re.sub(r"\]\([^)]*\)", "]", text)
        text = re.sub(r"^\s*```.*$", "", text, flags=re.MULTILINE)
        lost = words_of(text) - indexed.get(rel, set()) - LABELS
        if lost:
            missing.append((rel, lost))
    return missing


if __name__ == "__main__":
    main()
