#!/usr/bin/env bash

if [ -z "$SE_DOCS" ]; then
  echo "Error: SE_DOCS is not set. Are you in the SE dev shell?" >&2
  exit 1
fi

# Default scope order. Used as both the search-traversal order and the
# default ranking when no --scope filter is given.
DEFAULT_SCOPES=(manual contribute cli third-party)

show_help() {
  cat <<'EOF'
Usage: se-ext docs [command] [args]

Browse and search the Standard Ebooks documentation.

COMMANDS
  (none)                        Alias for `index`
  index                         Show the documentation index (INDEX.md)
  ls                            List all .md files (paths relative to docs root)
  search [opts] <regex>         Search all docs (pattern is ERE; see SEARCH OPTIONS)
  rule [--url] <number>...      Print manual rules or sections by their numbers,
                                e.g. 8.7.2.1 (--url prints its web URL instead)
  open <file>                 Print a doc file
  headings [<file>]             List the headings in a file with line numbers;
                                with no file, print an outline of the manual
  section <file> <heading>      Print a single section of a file
  lines <file> <range>          Print a line range with line numbers prefixed
  web [--url] <file>            Open the upstream web page for a doc in the
                                browser (--url prints the URL instead)
  --path                        Print the docs directory path
  --claude-md                   Print a CLAUDE.md snippet for agent access
  --help, -h                    Show this help

SEARCH OPTIONS
  -C, --context N               Lines of context around each match (default: 2)
  -A, --after N                 Lines of context after each match
  -B, --before N                Lines of context before each match
  --scope DIR                   Only search within DIR (manual, contribute, cli,
                                third-party). Repeatable.
  --exclude DIR                 Exclude DIR. Repeatable.
  --prose                       Skip matches inside code examples
  --lines                       Search the manual line by line, like the other
                                dirs, instead of rule by rule
  --files, -l, -c               Print the match count for each file and stop
  --max, -m N                   Stop after N matches (default: 30; 0 for no
                                limit). When matches are cut, a last line
                                says how many there were
  -w, --word                    Match whole words only (as grep -w does)
  --absolute                    Print absolute paths instead of relative
  -i, -E, -n, -r                Accepted for grep habits; they change nothing

Every manual heading and rule starts with its number from standardebooks.org,
e.g. `### 8.7.5 Quotation marks` and `- 8.7.2.1 If dialog ends in a ...`.
The numbers come from the manual's own build script, run on its latest tag.

The manual is searched rule by rule, through the index in manual/rules.tsv.
Each matching rule is printed once, on one line, as
`<rule> [<heading>] <text of the rule>`. The heading is `section` when the
match is a section of its own. The text leaves out numbered sub-rules. If the
text is longer than 300 characters, only the sentences around the match are
printed, with `…` where text is cut. If the match is only in a code example,
the matching example line follows as `(in example: ...)`.

Rule hits come in three groups: sections whose title matches, then rules
whose text matches, then rules that match only in an example. Each group is
in manual order. Read the full rule with `rule <number>`. The -A, -B, and -C
options do not apply to rule hits.

In the other dirs, and in the manual with --lines, each matching line is
printed as `<file>:<lineno>:[<rule> · <heading>] <text>`. The tag names the
rule and the heading that contain the match. Outside the manual, the tag
holds only the heading. Context lines are printed as `<file>-<lineno>-<text>`
with no tag, and `--` separates groups of lines.

The search is case-insensitive. The pattern is an ERE, so use `|` for
alternation, e.g.
    se-ext docs search 'proper noun|toponym|place name'
`\b` marks a word boundary, as in grep.

By default, results are ordered: manual > contribute > cli > third-party, and
paths are printed relative to the docs root. `<file>` accepts either a
relative path (e.g. `manual/8-typography.md`) or an absolute path.

`section`'s heading is a case-insensitive substring; on miss, the closest
matching headings are suggested. A number such as `8.7` matches only the
heading with that exact number.

`rule` prints each rule with all of its sub-rules and examples, or a whole
section when the number belongs to a heading. The first output line is
`<file>:<lineno>`. If the number does not exist, `rule` lists the numbers
that do exist under its parent.

`lines`'s range can be `N` (single line), `N-M` (inclusive), or `N+K`
(K lines starting at N). Output lines are prefixed `<lineno>:` so the
format matches `search` and `headings`.

`web` maps a doc to its source on the web: manual and contribute pages go to
standardebooks.org; third-party docs go to their GitHub source. The locally
generated `cli/` docs (dumps of `se --help`) have no web page.

When stdout is a terminal, `index` and `open` page through $PAGER (default
`less`); when piped or redirected, they dump raw so agents can consume them.

EXAMPLES
  se-ext docs
  se-ext docs ls
  se-ext docs search 'blockquote'
  se-ext docs search --scope manual --context 5 'proper noun|toponym'
  se-ext docs search --files --prose 'abbr'
  se-ext docs search --scope manual --prose --max 10 -w 'abbr'
  se-ext docs rule 8.7.2.1
  se-ext docs rule 8.10.4 8.10.5
  se-ext docs rule --url 8.7.2.1
  se-ext docs headings manual/4-semantics.md
  se-ext docs section manual/4-semantics.md 'Block-level elements'
  se-ext docs section manual/8-typography.md 8.7
  se-ext docs lines manual/8-typography.md 413-460
  se-ext docs lines manual/8-typography.md 413+50
  se-ext docs open cli/build.md
  se-ext docs web manual/8-typography.md
  se-ext docs web --url contribute/producers.md
EOF
}

# Resolve a file argument to an absolute path inside $SE_DOCS.
# Accepts either a path relative to $SE_DOCS or an already-absolute path.
resolve_doc() {
  local arg="$1"
  if [ -f "$arg" ]; then
    printf '%s\n' "$arg"
  elif [ -f "$SE_DOCS/$arg" ]; then
    printf '%s\n' "$SE_DOCS/$arg"
  else
    return 1
  fi
}

# Map a doc (absolute or relative path) to its upstream web URL.
# Prints the URL and returns 0 on success; returns 1 for docs with no web page.
doc_web_url() {
  local rel="${1#"$SE_DOCS"/}"   # normalize to a path relative to $SE_DOCS
  local stripped="${rel%.md}"
  case "$rel" in
    manual/*)
      # Version lives in the INDEX heading "Manual of Style (vX.Y.Z)".
      local ver
      ver=$(grep -m1 'Manual of Style' "$SE_DOCS/INDEX.md" 2>/dev/null \
              | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
      [ -n "$ver" ] || ver="latest"
      printf 'https://standardebooks.org/manual/%s/%s\n' "$ver" "${stripped#manual/}"
      ;;
    contribute/*)
      printf 'https://standardebooks.org/%s\n' "$stripped"
      ;;
    third-party/b-t-k/*)
      printf 'https://github.com/b-t-k/b-t-k.github.io/blob/main/%s\n' "${rel#third-party/b-t-k/}"
      ;;
    *)
      return 1
      ;;
  esac
}

emit_file() {
  local file="$1"
  if [ -t 1 ]; then
    ${PAGER:-less} "$file"
  else
    cat "$file"
  fi
}

claude_md_body() {
  cat <<'EOF'
## Standard Ebooks Documentation

The SE Manual of Style, contributor guides, and CLI reference are available
locally via the `se-ext docs` command. When answering questions about SE rules,
style, semantics, typography, metadata, or ebook production, use these local
docs instead of fetching from the internet.

- Index:             `se-ext docs` (or `se-ext docs index`)
- List all files:    `se-ext docs ls`
- Search (ERE):      `se-ext docs search '<regex>'`
                     `se-ext docs search --scope manual --prose --max 20 '<regex>'`
- Count per file:    `se-ext docs search --files '<regex>'`
- Read rules:        `se-ext docs rule 8.7.2.1` (or several: `rule 8.10.4 8.10.5`)
- A rule's web URL:  `se-ext docs rule --url 8.7.2.1`
- Outline a file:    `se-ext docs headings <file>`
- Manual outline:    `se-ext docs headings` (every numbered section)
- Extract a section: `se-ext docs section <file> '<heading or number>'`
- Read line range:   `se-ext docs lines <file> <N-M | N+K | N>`
- Read a whole file: `se-ext docs open <file>`

Every manual heading and rule starts with its number from standardebooks.org,
e.g. `### 8.7.5 Quotation marks` and `- 8.7.2.1 If dialog ends in a semicolon`.
Cite a rule by that number, e.g. "per 8.7.2.1".

A search of the manual returns one line per matching rule, with its number,
its heading, and its text:
`8.7.2.1 [8.7 Punctuation and spacing] If dialog ends in a semicolon, …`.
Numbered sub-rules are not in that line. A long rule shows only the
sentences around the match, with `…` where text is cut. When only a code
example matches, the line ends with `(in example: …)`. Sections whose title
matches come first, then rules whose text matches, then example-only
matches. Run `se-ext docs rule <number>` to read the full rule. `--lines`
searches the manual line by line instead.

The other dirs are searched line by line. Each hit has a tag with the heading
that contains it, e.g.
`contribute/how-tos/how-to-review-an-ebook-production-for-publication.md:11:[2. Typogrify] Run …`.
Context lines are printed as
`file-N-text` and have no tag.

The search is case-insensitive. The pattern is an ERE, so use `|` for
alternation: `se-ext docs search 'proper noun|toponym|place name'`. Results
are ordered manual > contribute > cli > third-party. The options are:

- `--scope DIR` and `--exclude DIR` limit the search to some of manual,
  contribute, cli, and third-party.
- `-C N` (default 2), `-A N`, and `-B N` set the number of context lines in
  line-by-line results.
- `--prose` skips matches inside code examples.
- `--lines` searches the manual line by line, with context.
- `--files` prints the match count for each file. Use it to narrow a broad
  search before you read the hits.
- `--max N` stops after N matches. The default is 30, and `--max 0` shows
  all. When matches are cut, the last line says how many there were.
- `-w` matches whole words. `\b` also works.
- `--absolute` prints full paths.

Paths in the output are relative to the docs root. Pass them straight to
`open`, `headings`, `section`, and `lines`. You should not need a generic
file-read tool for anything under the SE docs root.
EOF
}

# Print all .md files relative to $SE_DOCS, sorted.
list_docs() {
  (cd "$SE_DOCS" && find . -type f -name '*.md' | sed 's|^\./||' | LC_ALL=C sort)
}

# Suggest up to 3 headings whose words overlap with $target.
# Used when `section` finds no substring match.
suggest_headings() {
  local file="$1" target="$2"
  awk -v target="$target" '
    function is_stopword(w) {
      return (w == "and" || w == "the" || w == "for" || w == "are" || \
              w == "with" || w == "but" || w == "not" || w == "from" || \
              w == "this" || w == "that" || w == "into" || w == "when")
    }
    BEGIN {
      n = split(tolower(target), words, /[^a-z0-9]+/)
    }
    /^#+ / {
      match($0, /^#+/)
      level = RLENGTH
      htext = substr($0, level + 2)
      htext_lower = tolower(htext)
      score = 0
      for (i = 1; i <= n; i++) {
        w = words[i]
        if (length(w) >= 3 && !is_stopword(w) && index(htext_lower, w) > 0) {
          score++
        }
      }
      if (score > 0) printf "%d\t%d\t%s\n", score, NR, htext
    }
  ' "$file" | LC_ALL=C sort -rn -k1,1 | head -3 | awk -F'\t' '{ printf "  line %s: %s\n", $2, $3 }'
}

search_rules() {
  (cd "$SE_DOCS" && SE_DOCS_PATTERN="$pattern" gawk -v prose="$prose" -v files="$files_only" \
    -v max="$1" -v word="$word" -v root="$2" '
BEGIN {
  FS = "\t"
  IGNORECASE = 1
  pat = ENVIRON["SE_DOCS_PATTERN"]
  gsub(/\\b/, "\\y", pat)
  if (word) pat = "(^|[^[:alnum:]_])(" pat ")([^[:alnum:]_]|$)"
}
{
  example = ""
  if (($1 " " $5) !~ pat) {
    if (prose || $6 == "") next
    n = split($6, ex, "\037")
    for (i = 1; i <= n; i++) if (ex[i] ~ pat) { example = ex[i]; break }
    if (example == "") next
  }
  if (files) {
    if (!($2 in count)) order[++files_seen] = $2
    count[$2]++
    next
  }
  is_section = (index($4, $1 " ") == 1)
  label = is_section ? "section" : $4
  out = $1 " [" label "] " excerpt($5)
  if (example != "") {
    group = 3
    out = out "  (in example: " example ")"
  } else if (is_section && substr($4, length($1) + 2) ~ pat) {
    group = 1
  } else {
    group = 2
  }
  hits[group, ++size[group]] = out
}
END {
  for (i = 1; i <= files_seen; i++) printf "%d\t%s%s\n", count[order[i]], root, order[i]
  total = 0
  for (g = 1; g <= 3; g++) {
    for (i = 1; i <= size[g]; i++) {
      if (max > 0 && total >= max) break
      print hits[g, i]
      total++
    }
  }
  if (!files) print "\034" (size[1] + size[2] + size[3])
}
function excerpt(text,   s, e, start, stop, pre, rest, piece, len) {
  len = length(text)
  if (len <= 300) return text
  if (match(text, pat)) { s = RSTART; e = RSTART + RLENGTH } else { s = 1; e = 1 }
  pre = substr(text, 1, s - 1)
  start = 1
  while (match(substr(pre, start), /[.!?] /)) start += RSTART + RLENGTH - 1
  stop = e - 1
  do {
    rest = substr(text, stop + 1)
    stop = match(rest, /[.!?]( |$)/) ? stop + RSTART : len
  } while (stop - start < 120 && stop < len)
  if (stop - start > 300) {
    if (s - 120 > start) start = s - 120
    if (start + 300 < stop) stop = start + 300
  }
  if (start > 1) while (start < s && substr(text, start - 1, 1) != " ") start++
  if (stop < len) while (stop > e && substr(text, stop + 1, 1) != " " && substr(text, stop, 1) !~ /[.!?]/) stop--
  piece = substr(text, start, stop - start + 1)
  sub(/^ +/, "", piece)
  sub(/ +$/, "", piece)
  return (start > 1 ? "… " : "") piece (stop < len ? " …" : "")
}
    ' manual/rules.tsv)
}

# Run a search across the configured scope dirs.
# Globals consumed: pattern, before, after, scopes (array), absolute, prose,
# files_only, max_hits, word, lines_mode.
run_search() {
  local root="" s rule_out="" line_out="" rule_count=0 rule_all=0 line_count=0 line_all=0
  local line_max="$max_hits" line_scopes=() files=() after_rules=0 line_status=1
  [ "$absolute" = 1 ] && root="$SE_DOCS/"
  for s in "${scopes[@]}"; do
    if [ "$s" = manual ] && [ "$lines_mode" = 0 ] && [ -f "$SE_DOCS/manual/rules.tsv" ]; then
      rule_out=$(search_rules "$max_hits" "$root")
      if [ "$files_only" = 0 ]; then
        rule_all="${rule_out##*$'\034'}"
        rule_out="${rule_out%$'\034'*}"
        rule_out="${rule_out%$'\n'}"
      fi
      [ -n "$rule_out" ] && rule_count=$(printf '%s\n' "$rule_out" | wc -l)
    else
      line_scopes+=("$s")
    fi
  done
  [ -n "$rule_out" ] && printf '%s\n' "$rule_out"
  if [ "$max_hits" -gt 0 ] && [ "$files_only" = 0 ]; then
    line_max=$(( max_hits - rule_count ))
    [ "$line_max" -le 0 ] && line_max=-1
  fi
  if [ ${#line_scopes[@]} -gt 0 ]; then
    [ -n "$rule_out" ] && after_rules=1
    for s in "${line_scopes[@]}"; do
      while IFS= read -r f; do
        files+=("$root$f")
      done < <(cd "$SE_DOCS" && find "$s" -type f -name '*.md' | sort -V)
    done
    line_status=0
    line_out=$(search_lines "$line_max" "$after_rules" "${files[@]}") || line_status=1
    if [ "$files_only" = 0 ]; then
      line_all="${line_out##*$'\034'}"
      line_out="${line_out%$'\034'*}"
      line_out="${line_out%$'\n'}"
      line_count=$(printf '%s\n' "$line_out" | grep -c '^[^ ]*:[0-9]*:' || true)
    fi
    [ -n "$line_out" ] && printf '%s\n' "$line_out"
  fi
  if [ -z "$rule_out" ] && [ "$line_status" != 0 ]; then
    echo "No matches." >&2
    return 1
  fi
  local shown=$(( rule_count + line_count )) all=$(( rule_all + line_all ))
  if [ "$files_only" = 0 ] && [ "$all" -gt "$shown" ]; then
    echo "($shown of $all matches shown. Use --max 0 for all, --files to see where they are, or a narrower pattern.)"
  fi
  return 0
}

search_lines() {
  local max="$1" after_rules="$2"
  shift 2
  (cd "$SE_DOCS" && SE_DOCS_PATTERN="$pattern" gawk -v before="$before" -v after="$after" \
    -v prose="$prose" -v files="$files_only" -v max="$max" -v word="$word" -v printed="$after_rules" \
    '
BEGIN {
  IGNORECASE = 1
  pat = ENVIRON["SE_DOCS_PATTERN"]
  gsub(/\\b/, "\\y", pat)
  if (word) pat = "(^|[^[:alnum:]_])(" pat ")([^[:alnum:]_]|$)"
  total = 0
  any = 0
}
FNR == 1 {
  if (NR > 1) flush()
  cur = FILENAME
  n = 0; incode = 0; depth = 0; hcount = 0
  delete lines; delete code; delete label
}
{
  n = FNR
  lines[n] = $0
  if ($0 ~ /^ *```/) {
    code[n] = 1
    incode = !incode
  } else {
    code[n] = incode
  }
  if (!code[n] && $0 ~ /^#+ /) {
    match($0, /^#+/)
    lvl = RLENGTH
    htext[lvl] = substr($0, lvl + 2)
    for (l = lvl + 1; l <= 6; l++) delete htext[l]
    hcount = lvl
    depth = 0
  } else if (!code[n] && $0 ~ /[^ ]/) {
    match($0, /^ */)
    ind = RLENGTH
    num = ""
    if (match($0, /^ *- [0-9]+(\.[0-9]+)+ /)) {
      num = substr($0, ind + 3)
      sub(/ .*/, "", num)
    }
    while (depth > 0 && sind[depth] >= ind) depth--
    if (num != "") {
      depth++
      sind[depth] = ind
      snum[depth] = num
    }
  }
  h = ""
  for (l = hcount; l >= 1; l--) if (l in htext) { h = htext[l]; break }
  if (depth > 0) label[n] = snum[depth] (h != "" ? " · " h : "")
  else label[n] = h
}
END {
  if (NR > 0) flush()
  if (!files) print "\034" found
  if (!any) exit 1
}
function flush(   i, j, count, prev, hits, show) {
  count = 0
  for (i = 1; i <= n; i++) {
    hits[i] = 0
    if ((lines[i] ~ pat) && !(prose && code[i])) found++
    else continue
    if (max < 0 || (max > 0 && total >= max)) continue
    {
      hits[i] = 1
      count++
      if (!files) total++
    }
  }
  if (count == 0) return
  any = 1
  if (files) {
    printf "%d\t%s\n", count, cur
    return
  }
  for (i = 1; i <= n; i++) {
    if (!hits[i]) continue
    for (j = i - before; j <= i + after; j++) if (j >= 1 && j <= n) show[j] = 1
  }
  prev = -1
  for (i = 1; i <= n; i++) {
    if (!(i in show)) continue
    if (printed && i != prev + 1) print "--"
    if (hits[i]) printf "%s:%d:%s%s\n", cur, i, (label[i] != "" ? "[" label[i] "] " : ""), lines[i]
    else printf "%s-%d-%s\n", cur, i, lines[i]
    printed = 1
    prev = i
  }
}
    ' "$@")
}

print_rule() {
  local num="$1" index row parent children rel start file
  index="$SE_DOCS/manual/rules.tsv"
  row=$(gawk -F'\t' -v n="$num" '$1 == (n "") { print $2 "\t" $3; exit }' "$index")
  if [ -z "$row" ]; then
    echo "Error: the manual has no rule $num" >&2
    parent="${num%.*}"
    [ "$parent" = "$num" ] && parent=""
    children=$(gawk -F'\t' -v p="$parent" '
      { k = split($1, a, ".") }
      p == "" && k == 1 { print $1; next }
      p != "" && index($1, p ".") == 1 && k == split(p, b, ".") + 1 { print $1 }
    ' "$index" | sort -V | tr '\n' ' ')
    if [ -n "$children" ]; then
      echo "Numbers under ${parent:-the manual}: $children" >&2
    fi
    return 1
  fi
  rel="${row%%$'\t'*}"
  start="${row##*$'\t'}"
  file="$SE_DOCS/$rel"
  if [ "$url_only" = 1 ]; then
    printf '%s#%s\n' "$(doc_web_url "$file")" "$num"
    return 0
  fi
  gawk -v start="$start" -v rel="$rel" '
    NR < start { next }
    NR == start {
      if ($0 ~ /^#+ /) { kind = "h"; match($0, /^#+/); depth = RLENGTH }
      else { kind = "r"; match($0, /^ */); ind = RLENGTH }
      buf[++k] = $0; next
    }
    kind == "h" {
      if ($0 ~ /^#+ /) { match($0, /^#+/); if (RLENGTH <= depth) exit }
      buf[++k] = $0; next
    }
    {
      if ($0 ~ /^#+ /) exit
      if ($0 ~ /[^ ]/) { match($0, /^ */); if (RLENGTH <= ind) exit }
      buf[++k] = $0
    }
    END {
      while (k > 0 && buf[k] !~ /[^ ]/) k--
      printf "%s:%d\n", rel, start
      for (i = 1; i <= k; i++) print buf[i]
    }
  ' "$file"
}

case "${1:-}" in
  --help|-h)
    show_help
    ;;
  --path)
    echo "$SE_DOCS"
    ;;
  --claude-md)
    echo "# Add this to your project's CLAUDE.md:"
    echo
    claude_md_body
    ;;
  ls)
    list_docs
    ;;
  search)
    shift
    pattern=""
    before=2
    after=2
    absolute=0
    prose=0
    files_only=0
    lines_mode=0
    max_hits=30
    word=0
    scopes=()
    excludes=()
    while [ $# -gt 0 ]; do
      case "$1" in
        -C|--context)
          before="$2"; after="$2"; shift 2 ;;
        --context=*)
          before="${1#--context=}"; after="$before"; shift ;;
        -C[0-9]*)
          before="${1#-C}"; after="$before"; shift ;;
        -A|--after)
          after="$2"; shift 2 ;;
        -B|--before)
          before="$2"; shift 2 ;;
        --lines)
          lines_mode=1; shift ;;
        --prose)
          prose=1; shift ;;
        --files|-l|-c)
          files_only=1; shift ;;
        --max|-m)
          max_hits="$2"; shift 2 ;;
        --max=*)
          max_hits="${1#--max=}"; shift ;;
        -w|--word)
          word=1; shift ;;
        -i|-E|-n|-r|-in|-ni|-iE|-Ei)
          shift ;;
        --scope)
          scopes+=("$2"); shift 2 ;;
        --scope=*)
          scopes+=("${1#--scope=}"); shift ;;
        --exclude)
          excludes+=("$2"); shift 2 ;;
        --exclude=*)
          excludes+=("${1#--exclude=}"); shift ;;
        --absolute)
          absolute=1; shift ;;
        --)
          shift
          pattern="$*"
          break ;;
        -*)
          echo "se-ext docs search: unknown option '$1'" >&2
          exit 1 ;;
        *)
          if [ -z "$pattern" ]; then
            pattern="$1"
          else
            echo "se-ext docs search: unexpected argument '$1' (pattern already set to '$pattern')" >&2
            exit 1
          fi
          shift ;;
      esac
    done

    if [ -z "$pattern" ]; then
      echo "Usage: se-ext docs search [opts] <regex>" >&2
      echo "Run 'se-ext docs --help' for options." >&2
      exit 1
    fi

    for value in "$before" "$after" "$max_hits"; do
      if ! [[ "$value" =~ ^[0-9]+$ ]]; then
        echo "se-ext docs search: -A, -B, -C, and --max expect a non-negative integer (got '$value')" >&2
        exit 1
      fi
    done

    # Build effective scope list.
    if [ ${#scopes[@]} -eq 0 ]; then
      scopes=("${DEFAULT_SCOPES[@]}")
    fi
    if [ ${#excludes[@]} -gt 0 ]; then
      filtered=()
      for s in "${scopes[@]}"; do
        skip=0
        for e in "${excludes[@]}"; do
          if [ "$s" = "$e" ]; then skip=1; break; fi
        done
        [ "$skip" = 0 ] && filtered+=("$s")
      done
      scopes=("${filtered[@]}")
    fi
    if [ ${#scopes[@]} -eq 0 ]; then
      echo "se-ext docs search: no scopes left after filtering" >&2
      exit 1
    fi

    # Validate that scopes exist.
    for s in "${scopes[@]}"; do
      if [ ! -d "$SE_DOCS/$s" ]; then
        echo "se-ext docs search: scope '$s' does not exist under $SE_DOCS" >&2
        exit 1
      fi
    done

    run_search
    ;;
  open)
    if [ -z "${2:-}" ]; then
      echo "Usage: se-ext docs open <file>" >&2
      echo "Example: se-ext docs open manual/8-typography.md" >&2
      exit 1
    fi
    if ! file=$(resolve_doc "$2"); then
      echo "Error: $2 not found in docs" >&2
      exit 1
    fi
    emit_file "$file"
    ;;
  headings)
    if [ -z "${2:-}" ]; then
      gawk -F'\t' 'index($4, $1 " ") == 1 {
        depth = split($1, parts, ".")
        printf "%*s%s\n", 2 * (depth - 1), "", $4
      }' "$SE_DOCS/manual/rules.tsv"
      exit 0
    fi
    if ! file=$(resolve_doc "$2"); then
      echo "Error: $2 not found in docs" >&2
      exit 1
    fi
    grep -nE '^#+ ' "$file"
    ;;
  section)
    if [ -z "${2:-}" ] || [ -z "${3:-}" ]; then
      echo "Usage: se-ext docs section <file> <heading>" >&2
      exit 1
    fi
    if ! file=$(resolve_doc "$2"); then
      echo "Error: $2 not found in docs" >&2
      exit 1
    fi
    numeric=0
    [[ "$3" =~ ^[0-9]+(\.[0-9]+)*$ ]] && numeric=1
    output=$(awk -v target="$3" -v numeric="$numeric" '
      /^#+ / {
        match($0, /^#+/)
        level = RLENGTH
        htext = substr($0, level + 2)
        if (found && level <= depth) { exit }
        if (!found && (numeric ? (htext == target || index(htext, target " ") == 1) : index(tolower(htext), tolower(target)) > 0)) {
          found = 1
          depth = level
        }
      }
      found { print }
    ' "$file")
    if [ -z "$output" ]; then
      echo "Error: no heading matching '$3' found in $2" >&2
      suggestions=$(suggest_headings "$file" "$3")
      if [ -n "$suggestions" ]; then
        echo "Did you mean:" >&2
        printf '%s\n' "$suggestions" >&2
      fi
      exit 1
    fi
    printf '%s\n' "$output"
    ;;
  rule)
    shift
    url_only=0
    nums=()
    while [ $# -gt 0 ]; do
      case "$1" in
        --url) url_only=1; shift ;;
        -*)
          echo "se-ext docs rule: unknown option '$1'" >&2
          exit 1 ;;
        *)
          nums+=("$1"); shift ;;
      esac
    done
    if [ ${#nums[@]} -eq 0 ]; then
      echo "Usage: se-ext docs rule [--url] <number>..." >&2
      echo "Example: se-ext docs rule 8.10.4 8.10.5" >&2
      exit 1
    fi
    status=0
    first=1
    for num in "${nums[@]}"; do
      num="${num#§}"
      num="${num%.}"
      if ! [[ "$num" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
        echo "Error: '$num' is not a rule number, e.g. 8.7.2.1" >&2
        status=1
        continue
      fi
      if [ "$first" = 0 ] && [ "$url_only" = 0 ]; then
        echo
      fi
      first=0
      print_rule "$num" || status=1
    done
    exit "$status"
    ;;
  lines)
    if [ -z "${2:-}" ] || [ -z "${3:-}" ]; then
      echo "Usage: se-ext docs lines <file> <range>" >&2
      echo "Range: N | N-M | N+K (e.g. 42, 100-150, 100+50)" >&2
      exit 1
    fi
    if ! file=$(resolve_doc "$2"); then
      echo "Error: $2 not found in docs" >&2
      exit 1
    fi
    range="$3"
    if [[ "$range" =~ ^([0-9]+)$ ]]; then
      start="${BASH_REMATCH[1]}"; end="$start"
    elif [[ "$range" =~ ^([0-9]+)-([0-9]+)$ ]]; then
      start="${BASH_REMATCH[1]}"; end="${BASH_REMATCH[2]}"
    elif [[ "$range" =~ ^([0-9]+)\+([0-9]+)$ ]]; then
      start="${BASH_REMATCH[1]}"
      count="${BASH_REMATCH[2]}"
      if [ "$count" -lt 1 ]; then
        echo "se-ext docs lines: count must be >= 1" >&2
        exit 1
      fi
      end=$(( start + count - 1 ))
    else
      echo "se-ext docs lines: invalid range '$range' (expected N, N-M, or N+K)" >&2
      exit 1
    fi
    if [ "$start" -lt 1 ]; then
      echo "se-ext docs lines: start must be >= 1" >&2
      exit 1
    fi
    if [ "$end" -lt "$start" ]; then
      echo "se-ext docs lines: end ($end) must be >= start ($start)" >&2
      exit 1
    fi
    awk -v s="$start" -v e="$end" '
      NR > e { exit }
      NR >= s { printf "%d:%s\n", NR, $0 }
    ' "$file"
    ;;
  web)
    shift
    print_only=0
    file_arg=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --url|--print) print_only=1; shift ;;
        -*)
          echo "se-ext docs web: unknown option '$1'" >&2
          exit 1 ;;
        *)
          if [ -z "$file_arg" ]; then
            file_arg="$1"
          else
            echo "se-ext docs web: unexpected argument '$1'" >&2
            exit 1
          fi
          shift ;;
      esac
    done
    if [ -z "$file_arg" ]; then
      echo "Usage: se-ext docs web [--url] <file>" >&2
      echo "Example: se-ext docs web manual/8-typography.md" >&2
      exit 1
    fi
    if ! file=$(resolve_doc "$file_arg"); then
      echo "Error: $file_arg not found in docs" >&2
      exit 1
    fi
    if ! url=$(doc_web_url "$file"); then
      echo "Error: $file_arg has no upstream web page (cli/ docs are generated locally from 'se --help')." >&2
      exit 1
    fi
    if [ "$print_only" = 1 ]; then
      printf '%s\n' "$url"
    elif command -v xdg-open >/dev/null 2>&1; then
      echo "Opening: $url"
      xdg-open "$url" >/dev/null 2>&1 &
    else
      echo "xdg-open not found; URL is:" >&2
      printf '%s\n' "$url"
    fi
    ;;
  index|"")
    emit_file "$SE_DOCS/INDEX.md"
    ;;
  *)
    echo "se-ext docs: unknown command '$1'" >&2
    echo "Run 'se-ext docs --help' for usage." >&2
    exit 1
    ;;
esac
