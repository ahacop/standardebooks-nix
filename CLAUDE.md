# Project Instructions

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

## Maintainer Scripts

- `just update-docs` (`scripts/build-se-docs.sh`) — rebuild the docs from upstream sources
- `just check-docs` (`scripts/check-se-docs.sh`) — check if docs are outdated
