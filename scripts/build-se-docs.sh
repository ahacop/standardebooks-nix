#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FINAL_DIR="$REPO_ROOT/docs/se-manual"
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
DOCS_DIR="$TMP_DIR/se-manual"
VERSIONS_FILE="$DOCS_DIR/.versions"

# Dependencies: curl, gh, git, jq, nix, se
for cmd in curl gh git jq nix se; do
  if ! command -v "$cmd" &>/dev/null; then
    echo "Error: $cmd is required but not found" >&2
    exit 1
  fi
done

echo "Building SE docs into $FINAL_DIR"
echo ""

mkdir -p "$DOCS_DIR/manual" "$DOCS_DIR/contribute/how-tos" "$DOCS_DIR/third-party" "$DOCS_DIR/cli"

# ─── 1. Manual (built locally with upstream's build-manual at the latest tag) ─

echo "==> Building manual..."

MANUAL_TAG=$(gh api repos/standardebooks/manual/tags --jq '.[0].name')
echo "    Latest tag: $MANUAL_TAG"

git -c advice.detachedHead=false clone -q --depth 1 --branch "$MANUAL_TAG" \
  https://github.com/standardebooks/manual "$TMP_DIR/manual-src"

MANUAL_ENV=$(nix build --no-link --print-out-paths "$REPO_ROOT#se-manual-env")
mkdir -p "$TMP_DIR/manual-html"
PATH="$MANUAL_ENV/bin:$PATH" python "$TMP_DIR/manual-src/build-manual" \
  "$TMP_DIR/manual-src" "$TMP_DIR/manual-html"

"$MANUAL_ENV/bin/python" "$REPO_ROOT/scripts/html-to-md.py" \
  "$TMP_DIR/manual-html" "$DOCS_DIR/manual"

HTML_NUMBERS=$(cat "$TMP_DIR"/manual-html/[0-9]*-*.php \
  | grep -oE 'id="[0-9]+(\.[0-9]+)*"' | sed -E 's/id="(.*)"/\1/' | sort)
INDEX_NUMBERS=$(cut -f1 "$DOCS_DIR/manual/rules.tsv" | sort)
NUMBER_COUNT=$(echo "$HTML_NUMBERS" | grep -c . || true)
if [ "$NUMBER_COUNT" -lt 500 ]; then
  echo "Error: build-manual produced only $NUMBER_COUNT rule numbers." >&2
  echo "Its output format likely changed; update scripts/html-to-md.py." >&2
  exit 1
fi
if [ "$HTML_NUMBERS" != "$INDEX_NUMBERS" ]; then
  echo "Error: manual/rules.tsv does not hold the same rule numbers as build-manual's HTML:" >&2
  diff <(echo "$HTML_NUMBERS") <(echo "$INDEX_NUMBERS") | head -20 >&2
  exit 1
fi
if cut -f3 "$DOCS_DIR/manual/rules.tsv" | grep -qx 0; then
  echo "Error: some rules in manual/rules.tsv have no line number in the markdown." >&2
  exit 1
fi
echo "    $NUMBER_COUNT rule numbers"

# ─── 2. Contribute pages (rendered HTML from standardebooks.org) ─────────────

echo "==> Fetching contribute pages..."

WEB_SHA=$(gh api 'repos/standardebooks/web/commits?path=www/contribute&per_page=1' --jq '.[0].sha' | cut -c1-12)
echo "    Web repo contribute SHA: $WEB_SHA"

# Top-level contribute pages
CONTRIBUTE_PAGES=(
  "producers"
  "producing-an-ebook-step-by-step"
  "a-basic-standard-ebooks-source-folder"
  "tips-for-editors-and-proofreaders"
)

for page in "${CONTRIBUTE_PAGES[@]}"; do
  echo "    Fetching $page"
  curl -fsS "https://standardebooks.org/contribute/$page" -o "$TMP_DIR/$page.html"
  "$MANUAL_ENV/bin/python" "$REPO_ROOT/scripts/html-to-md.py" page \
    "$TMP_DIR/$page.html" "$DOCS_DIR/contribute/$page.md"
done

# How-to pages
HOWTO_PAGES=(
  "common-issues-when-working-on-public-domain-ebooks"
  "how-to-choose-and-create-a-cover-image"
  "how-to-conquer-complex-drama-formatting"
  "how-to-create-figures-for-music-scores"
  "how-to-create-svgs-from-maps-with-several-colors"
  "how-to-review-an-ebook-production-for-publication"
  "how-to-structure-and-style-large-poetic-productions"
  "things-to-look-out-for-when-proofreading"
)

for page in "${HOWTO_PAGES[@]}"; do
  echo "    Fetching how-tos/$page"
  curl -fsS "https://standardebooks.org/contribute/how-tos/$page" -o "$TMP_DIR/how-to-$page.html"
  "$MANUAL_ENV/bin/python" "$REPO_ROOT/scripts/html-to-md.py" page \
    "$TMP_DIR/how-to-$page.html" "$DOCS_DIR/contribute/how-tos/$page.md"
done

# ─── 3. b-t-k Hints and Tricks (markdown from GitHub) ────────────────────────

echo "==> Fetching b-t-k hints and tricks..."

BTK_SHA=$(gh api 'repos/b-t-k/b-t-k.github.io/commits?per_page=1' --jq '.[0].sha' | cut -c1-12)
echo "    b-t-k SHA: $BTK_SHA"

# Fetch the guide parts and ebook reference files
for file in a-guide/part-1.md a-guide/part-2.md a-guide/part-3.md \
            ebook/base-css.md ebook/checklist.md ebook/how-tos.md ebook/templates.md; do
  dir=$(dirname "$file")
  base=$(basename "$file")
  mkdir -p "$DOCS_DIR/third-party/b-t-k/$dir"
  echo "    Fetching $file"
  curl -sS "https://raw.githubusercontent.com/b-t-k/b-t-k.github.io/main/$file" \
    -o "$DOCS_DIR/third-party/b-t-k/$dir/$base"
done

# ─── 4. CLI help (se subcommand dumps) ───────────────────────────────────────

echo "==> Dumping CLI help..."

# se 3.0.5+ colorizes subcommand --help with ANSI escapes even when piped to a
# non-TTY; NO_COLOR keeps the captured help as plain text for the docs.
export NO_COLOR=1

SE_VERSION=$(se --version 2>&1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || echo "unknown")
echo "    se version: $SE_VERSION"

# Top-level help
{
  echo "# se — Standard Ebooks Toolset ($SE_VERSION)"
  echo ""
  se --help 2>&1
} > "$DOCS_DIR/cli/README.md"

# Each subcommand. `se --help` lists them one per line as indented bullets:
#
#     <COMMAND>
#
#         The command to execute; one of:
#
#         • add-file
#         • british2american
#
# Match only lines holding a lone bullet plus a lowercase command name, so
# wrapped prose elsewhere in the help can never be mistaken for a command.
SUBCOMMANDS=$(se --help 2>&1 \
  | sed -n 's/^[[:space:]]*•[[:space:]]*\([a-z][a-z0-9-]*\)[[:space:]]*$/\1/p' \
  | sort -u)

# A help-format change upstream would silently produce a near-empty or
# nonsense command list, so refuse to write the CLI docs from one.
SUBCOMMAND_COUNT=$(echo "$SUBCOMMANDS" | grep -c . || true)
if [ "$SUBCOMMAND_COUNT" -lt 20 ]; then
  echo "Error: parsed only $SUBCOMMAND_COUNT subcommands from 'se --help'." >&2
  echo "The help format likely changed; update the parser in $0." >&2
  exit 1
fi

for cmd in $SUBCOMMANDS; do
  if [ -z "$cmd" ]; then continue; fi
  echo "    se $cmd"
  {
    echo "# se $cmd"
    echo ""
    echo '```'
    se "$cmd" --help 2>&1 || true
    echo '```'
  } > "$DOCS_DIR/cli/$cmd.md"
done

# ─── 5. Generate INDEX.md ────────────────────────────────────────────────────

echo "==> Generating INDEX.md..."

# Extract a clean title from a markdown file's first heading
md_title() {
  grep -m1 '^#' "$1" | sed 's/^#* //; s/<[^>]*>//g; s/\[↺\]([^)]*)//g' | tr -s ' ' || basename "$1" .md
}

{
  echo "# Standard Ebooks Documentation Index"
  echo ""
  echo "Local mirror of Standard Ebooks documentation for agent/tool consumption."
  echo "Built by \`scripts/build-se-docs.sh\`. Check for updates with \`scripts/check-se-docs.sh\`."
  echo ""

  echo "## Manual of Style (v$MANUAL_TAG)"
  echo ""
  for f in $(printf '%s\n' "$DOCS_DIR"/manual/*.md | sort -V); do
    name=$(basename "$f" .md)
    echo "- [$(md_title "$f")](manual/$name.md)"
  done
  echo ""

  echo "## Contribute Guides"
  echo ""
  for f in "$DOCS_DIR"/contribute/*.md; do
    name=$(basename "$f" .md)
    echo "- [$(md_title "$f")](contribute/$name.md)"
  done
  echo ""

  echo "### How-Tos"
  echo ""
  for f in "$DOCS_DIR"/contribute/how-tos/*.md; do
    name=$(basename "$f" .md)
    echo "- [$(md_title "$f")](contribute/how-tos/$name.md)"
  done
  echo ""

  echo "## b-t-k Hints and Tricks"
  echo ""
  for f in "$DOCS_DIR"/third-party/b-t-k/a-guide/*.md; do
    name=$(basename "$f" .md)
    echo "- [$(md_title "$f")](third-party/b-t-k/a-guide/$name.md)"
  done
  for f in "$DOCS_DIR"/third-party/b-t-k/ebook/*.md; do
    name=$(basename "$f" .md)
    echo "- [$(md_title "$f")](third-party/b-t-k/ebook/$name.md)"
  done
  echo ""

  echo "## CLI Reference (se $SE_VERSION)"
  echo ""
  echo "- [Overview](cli/README.md)"
  for f in "$DOCS_DIR"/cli/*.md; do
    name=$(basename "$f" .md)
    if [ "$name" = "README" ]; then continue; fi
    echo "- [se $name](cli/$name.md)"
  done
} > "$DOCS_DIR/INDEX.md"

# ─── 6. Write .versions ─────────────────────────────────────────────────────

cat > "$VERSIONS_FILE" <<EOF
manual_tag=$MANUAL_TAG
web_sha=$WEB_SHA
btk_sha=$BTK_SHA
se_version=$SE_VERSION
fetched=$(date +%Y-%m-%d)
EOF

echo ""
rm -rf "$FINAL_DIR"
mv "$DOCS_DIR" "$FINAL_DIR"
VERSIONS_FILE="$FINAL_DIR/.versions"

echo "Done. Versions pinned:"
cat "$VERSIONS_FILE"
echo ""
echo "Docs written to $FINAL_DIR"
find "$FINAL_DIR" -type f | wc -l | xargs -I{} echo "{} files total"
