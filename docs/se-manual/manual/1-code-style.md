# 1 XHTML, CSS, and SVG Code Style

The `se clean` tool in the [Standard Ebooks toolset](https://standardebooks.org/tools) formats XML, XHTML, CSS, and SVG code according to our style guidelines. The vast majority of the time its output is correct and no further modifications to code style are necessary.

## 1.1 XHTML formatting

- 1.1.1 The first line of all XHTML files is:

  ``` html
  <?xml version="1.0" encoding="utf-8"?>
  ```

- 1.1.2 The second line of all XHTML files is (replace `xml:lang="en-US"` with the [appropriate language tag](https://en.wikipedia.org/wiki/IETF_language_tag) for the file):

  ``` html
  <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" epub:prefix="z3998: http://www.daisy.org/z3998/2012/vocab/structure/, se: https://standardebooks.org/vocab/1.0" xml:lang="en-US">
  ```

- 1.1.3 Tabs are used for indentation.

- 1.1.4 Tag names are lowercase.

- 1.1.5 Elements whose content is [phrasing content](https://developer.mozilla.org/en-US/docs/Web/Guide/HTML/Content_categories#Phrasing_content) are on a single line, with no whitespace between the opening and closing tags and the content.

  Wrong:

  ``` html
  <p>
      It was a dark and stormy night...
  </p>
  ```

  Corrected:

  ``` html
  <p>It was a dark and stormy night...</p>
  ```

### 1.1.6 `<br/>` elements

- 1.1.6.1 `<br/>` elements within [phrasing content](https://developer.mozilla.org/en-US/docs/Web/Guide/HTML/Content_categories#Phrasing_content) are on the same line as the preceding phrasing content, and are followed by a newline.

  Wrong:

  ``` html
  <p>“Pray for the soul of the
  <br/>
  Demoiselle Jeanne D’Ys.</p>
  ```

  Wrong:

  ``` html
  <p>“Pray for the soul of the
  <br/>Demoiselle Jeanne D’Ys.</p>
  ```

  Corrected:

  ``` html
  <p>“Pray for the soul of the<br/>
  Demoiselle Jeanne D’Ys.</p>
  ```

- 1.1.6.2 The next indentation level after a `<br/>` element is the same as the previous indentation level.

  Wrong:

  ``` html
  <p>“Pray for the soul of the<br/>
      Demoiselle Jeanne D’Ys,<br/>
      who died<br/>
      in her youth for love of<br/>
      Philip, a Stranger.</p>
  ```

  Corrected:

  ``` html
  <p>“Pray for the soul of the<br/>
  Demoiselle Jeanne D’Ys,<br/>
  who died<br/>
  in her youth for love of<br/>
  Philip, a Stranger.</p>
  ```

- 1.1.6.3 The closing tag of the phrasing content broken by a `<br/>` element is on the same line as the last line of the phrasing content.

  Wrong:

  ``` html
  <p>“Pray for the soul of the<br/>
  Demoiselle Jeanne D’Ys.
  </p>
  ```

  Corrected:

  ``` html
  <p>“Pray for the soul of the<br/>
  Demoiselle Jeanne D’Ys.</p>
  ```

- 1.1.6.4 `<br/>` elements have phrasing content both before and after; they don’t appear with phrasing content only before, or only after.

  Wrong:

  ``` html
  <p>“Pray for the soul of the<br/>
  Demoiselle Jeanne D’Ys<br/></p>
  ```

  Corrected:

  ``` html
  <p>“Pray for the soul of the<br/>
  Demoiselle Jeanne D’Ys</p>
  ```

### 1.1.7 Attributes

- 1.1.7.1 Attributes are in alphabetical order.

- 1.1.7.2 Attributes, their namespaces, and their values are lowercase, except for values which are IETF language tags. In IETF language tags, the country subtag is capitalized.

  Wrong:

  ``` html
  <section EPUB:TYPE="CHAPTER" XML:LANG="EN-US">...</section>
  ```

  Corrected:

  ``` html
  <section epub:type="chapter" xml:lang="en-US">...</section>
  ```

- 1.1.7.3 The string `utf-8` is lowercase.

## 1.2 CSS formatting

- 1.2.1 The first two lines of all CSS files are:

  ``` css
  @charset "utf-8";
  @namespace epub "http://www.idpf.org/2007/ops";
  ```

- 1.2.2 Tabs are used for indentation.

- 1.2.3 Selectors, properties, and values are lowercase.

### 1.2.4 Selectors

- 1.2.4.1 Selectors are each on their own line, directly followed by a comma or a brace with no whitespace in between.

  Wrong:

  ``` css
  abbr[epub|type~="se:era"], abbr[epub|type~="se:temperature"]{
      font-variant: all-small-caps;
  }
  ```

  Corrected:

  ``` css
  abbr[epub|type~="se:era"],
  abbr[epub|type~="se:temperature"]{
      font-variant: all-small-caps;
  }
  ```

- 1.2.4.2 Complete selectors are separated by exactly one blank line.

  Wrong:

  ``` css
  abbr[epub|type~="se:era"]{
      font-variant: all-small-caps;
  }


  strong{
      font-weight: normal;
      font-variant: small-caps;
  }
  ```

  Corrected:

  ``` css
  abbr[epub|type~="se:era"]{
      font-variant: all-small-caps;
  }

  strong{
      font-weight: normal;
      font-variant: small-caps;
  }
  ```

- 1.2.4.3 Closing braces are on their own line.

### 1.2.5 Properties

- 1.2.5.1 Properties are each on their own line (even if the selector only has one property) and indented with a single tab.

  Wrong:

  ``` css
  abbr[epub|type~="se:era"]{ font-variant: all-small-caps; }
  ```

  Corrected:

  ``` css
  abbr[epub|type~="se:era"]{
      font-variant: all-small-caps;
  }
  ```

- 1.2.5.2 *Where possible*, properties are in alphabetical order.

  This isn’t always possible if a property is attempting to override a previous property in the same selector, and in some other cases.

- 1.2.5.3 Properties are directly followed by a colon, then a single space, then the property value.

  Wrong:

  ``` css
  blockquote{
      margin-left:    1em;
      margin-right:   1em;
      border:none;
  }
  ```

  Corrected:

  ``` css
  blockquote{
      margin-left: 1em;
      margin-right: 1em;
      border: none;
  }
  ```

- 1.2.5.4 Property values are directly followed by a semicolon, even if it’s the last value in a selector.

  Wrong:

  ``` css
  abbr[epub|type~="se:era"]{
      font-variant: all-small-caps
  }
  ```

  Corrected:

  ``` css
  abbr[epub|type~="se:era"]{
      font-variant: all-small-caps;
  }
  ```

- 1.2.5.5 Property values that are numbers do not have a leading `0`.

  Wrong:

  ``` css
  margin: 0.5em
  ```

  Corrected:

  ``` css
  margin: .5em
  ```

#### 1.2.5.6 Fonts

- 1.2.5.6.1 Font sizes are never less than `1em` where possible.

- 1.2.5.6.2 When font size is changed in isolation, the keywords `larger` and `smaller` are used instead of specific unit measurements. Font sizes that are changed relatively in close proximity to each other may be specified in unit measurements to show their size relative to each other.

  Corrected:

  ``` html
  <header>
      <h2 epub:type="title">The Dance of Death</h2>
      <blockquote epub:type="epigraph">
          <p>“Many words for few things!”</p>
      </blockquote>
      <blockquote epub:type="epigraph">
          <p>“Death ends all; judgment comes to all.”</p>
      </blockquote>
      <p>Death Speaks</p>
  </header>
  ```

  Corrected:

  ``` css
  header blockquote + p{
      font-size: larger;
      font-variant: small-caps;
      font-weight: bold;
      text-indent: 0;
  }
  ```

  Corrected:

  ``` html
  <p class="continued">After sixty seconds I shouted:</p>
  <blockquote>
      <p>“Transvaaltruppentropentransporttrampelthiertreibertrauungsthraenentragoedie!”</p>
  </blockquote>
  <p class="continued">—and lit up the green fire! After waiting only forty seconds this time, I spread my arms abroad and thundered out the devastating syllables of this word of words:</p>
  <blockquote>
      <p>“Mekkamuselmannenmassenmenchenmoerdermohrenmuttermarmormonumentenmacher!”</p>
  </blockquote>
  ```

  Corrected:

  ``` css
  blockquote:nth-of-type(1) p{
      font-size: 1.2em;
  }

  blockquote:nth-of-type(2) p{
      font-size: 1.5em;
  }
  ```

## 1.3 SVG Formatting

- 1.3.1 SVG formatting follows the same directives as XHTML formatting (see 1.1).

## 1.4 Commits and Commit Messages

- 1.4.1 Commits are broken into single units of work. A single unit of work may be, for example, "fixing typos across 10 files", or "adding cover art", or "working on metadata".

- 1.4.2 Commits that introduce changes to the ebook text that might affect the meaning of the work are prefaced with the string `[Editorial]`, followed by a space, then the commit message. This makes it easy to search the repo history for commits that make editorial changes to the work. A rule of thumb is that if you think knowing about a change would be of interest to an informed but not necessarily professional or academic reader, then mark it as `[Editorial]`.

  Examples of things that *would* be marked as editorial changes:

  - Modernizing spelling and hyphenation.

  - Fixing what *might* be, but what might also *not be*, typos that are present in the source page scans.

  - Changing capitalization for better readability.

  - Correcting mismatched dashes or diacritics.

  Examples of things that *would not* be marked as editorial changes:

  - Fixing typos introduced by the transcription.

  - Fixing obvious, indisputable printer’s typos.

  - Converting British-style quotation to American-style.

  - Moving punctuation inside quotation marks.

  - Changing section ordinals to Roman numerals.
