# A documentation setup for jj-vet

Research note, 2 December 2026. Question: which documentation framework and
which static site generator suit jj-vet's docs, hosted on GitHub Pages,
written in Markdown, with the tooling provided by Nix.

**Answer.** Use Diátaxis as the framework, and Hugo with the Hextra theme as
the generator. Diátaxis fits because the repository already holds the two
hardest-to-write kinds, reference and explanation (with ADRs), and lacks only a
tutorial; the work is mostly splitting five mixed pages. Hugo fits because it
is one packaged binary (nixpkgs unstable, 0.170.0), has a Nushell lexer in its
highlighter (Chroma) where the Python and Prism highlighters have none, and
resolves the relative `.md` links the docs already use. Hextra costs three
things, each tested here: a `title` in each page's front matter, a one-line
render hook so that the existing `nushell` fence label is highlighted, and a
vendored copy of FlexSearch, because the theme otherwise downloads it during
the build and the build then fails in the Nix sandbox. The runner-up is
Zensical, which would need no front matter but cannot highlight Nushell today
and, when tested here, produced an empty site inside the Nix sandbox. Per-version
documentation builds are not needed now.

How to read this note: claims with a URL are from the project that owns them.
"Tested here" marks something run on 2026-12-02 against nixpkgs-unstable
revision `19160084b0cc42000496021458929aa1b5c34f81` (last modified 2026-11-30);
the scratch sites are not in the repository. "Not established" marks what
could not be settled.

## 1. Framework

### What the repository has

This note covers `README.md`, `CONTEXT.md`, `docs/{install,config,commands,git,github-actions,design}.md`,
the seven ADRs, `jj-vet.toml` and `scripts/check-links.nu`. The six `docs/`
pages have since been reorganised along the lines it recommends.

- The six `docs/` pages are 128 to 234 lines each. Their relative links use the
  form `./git.md`, `../README.md`, `../examples/rust.jj-vet.toml` and
  `./install.md#the-git-hooks`; `scripts/check-links.nu` checks them, anchors
  included, using GitHub's heading rule. The docs therefore read on GitHub as
  they stand, and that property is worth keeping.
- Fenced languages across README and docs: 24 unlabelled blocks (command
  output), 8 `bash`, 4 `nix`, 4 `toml`, 3 `yaml`, 3 `nushell`. All three
  `nushell` blocks are in `docs/install.md`. Nushell code that matters more
  sits inside TOML strings (`command = '''...'''` in `jj-vet.toml`) and is a
  TOML block to any highlighter.
- Duplicated prose: the "gate is `jj push`" argument appears in the README and
  again as the first section of `docs/design.md`; the jj and Nushell version
  floors appear in the README and in `docs/install.md`.
- There is no tutorial. README "Quick start" is the nearest thing.
- Tags: `v1` to `v1.2.1` (the jj-ci line) and `v2`, `v2.0.0`. Commit
  `73f84331` is `refactor!: rename jj-ci to jj-vet, with a visible jj-vet.toml`;
  v2 is the renamed product.

### What Diátaxis prescribes

Source: https://diataxis.fr/ (author Daniele Procida; the colophon,
https://diataxis.fr/colophon/, says its earlier ideas were presented in a
predecessor project made at Divio, 2014 to 2021, and that he now thinks he got
several aspects wrong). No version or release date is published; the GitHub
repository (https://github.com/evildmp/diataxis-documentation-framework) lists
no releases. Licence CC-BY-SA 4.0.

Four kinds of documentation, each answering one user need
(https://diataxis.fr/start-here/):

| Kind | Serves | Defining rule (from the kind's own page) |
| --- | --- | --- |
| Tutorial | acquiring skill, by action | A lesson. "Don't try to teach"; give the learner things to do, show the destination, deliver visible results early, minimise explanation, and be reliable for every user (https://diataxis.fr/tutorials/). |
| How-to guide | applying skill, by action | Directions for a competent user with a goal. Actions only, no digressions or teaching; titles say exactly what the guide shows (https://diataxis.fr/how-to-guides/). |
| Reference | applying skill, by knowledge | Neutral, accurate description; structure mirrors the product; short examples allowed, instructions and opinion are not (https://diataxis.fr/reference/). |
| Explanation | acquiring understanding | Why things are as they are: "design decisions, historical reasons, technical constraints", alternatives and opinions; no instructions or technical description (https://diataxis.fr/explanation/). |

The compass (https://diataxis.fr/compass/) classifies content with two
questions: does it inform action or cognition, and does it serve acquisition
(study) or application (work). It is meant to be applied at sentence scale as
well as page scale, which is how a mixed page is found.

Diátaxis is explicit that it is "a guide, not a plan": the four kinds are not a
required site layout, and the workflow page warns against creating an empty
section for each kind. It prescribes small iterations: pick any page, assess it
against the four needs, make one improvement, publish it, repeat
(https://diataxis.fr/how-to-use-diataxis/). It does not mention decision
records or glossaries; its explanation page names design decisions only as
subject matter.

### Alternatives

| Framework | What it is, from its own source | Fit for jj-vet |
| --- | --- | --- |
| Divio "documentation system" | Four kinds: tutorials, how-to guides, technical reference, explanation (https://docs.divio.com/documentation-system/). The page does not mention Diátaxis. | Same categories as Diátaxis, without its compass or workflow. No reason to prefer it. |
| Good Docs Project | Templates, not a structure. Core pack: concept, how-to, README, reference, release notes, troubleshooting, tutorial; other packs include glossary, installation guide, quickstart (https://www.thegooddocsproject.dev/template). Repository on GitLab, MIT No Attribution (https://gitlab.com/tgdp/templates); the site promotes release v1.6.0. | Useful as page skeletons once Diátaxis has told you which kind of page to write. Does not say how to split a mixed page. |
| DITA | OASIS standard for topic-based authoring in XML. Technical-content topic types include concept ("what is?"), task ("how to?", step by step) and reference (fast lookup), plus troubleshooting and glossary entry (https://docs.oasis-open.org/dita/dita/v1.3/os/part2-tech-content/dita-v1.3-os-part2-tech-content.html and the `concept`, `task`, `reference` pages beside it). | Its three main types line up with Diátaxis's how-to, reference and explanation, but it assumes XML tooling and maps. Not Markdown. Rejected. |
| Every Page is Page One | Mark Baker's approach: each topic self-contained and written for a reader arriving from search; topic type comes from the information need, not from a generic label; bottom-up linking (https://everypageispageone.com/the-book/). | A page-writing principle, compatible with Diátaxis. Useful for the reference and how-to pages, which readers will reach by search. Gives no site structure. |

Diátaxis is the choice because: its two axes classify the existing pages with
little argument (the page map below); its explanation kind has a natural home for
`design.md` and the ADRs; and its iterative workflow suits fixing five pages
rather than rewriting all of them. The cost is that it says nothing about
glossaries or ADRs, so those placements are a judgement call (below).

### Proposed page map

Assignments use the compass at section scale. "Split" marks a page that mixes
kinds today.

| Existing | Content | Kind | Action |
| --- | --- | --- | --- |
| `README.md` | opening paragraphs, quick start | landing | Keep as the GitHub landing page. Link to the site. |
| `README.md` | "The gate is `jj push`, not `jj commit`" | explanation | Duplicated in `design.md`; keep one copy (in explanation) and a two-sentence version in the README. |
| `README.md` | Requirements | reference | Duplicated in `install.md`; keep one. |
| `README.md` | Prior art | explanation | Merge with `design.md` "Prior art". |
| `docs/install.md` | "Two ways in", "On Windows" | how-to | Split: "Install jj-vet". |
| | "With Nix" intro, the output table, the home-manager option table | reference | Split: "Nix flake outputs and home-manager options". |
| | "With Nix" usage, "The home-manager module" | how-to | Split: "Install with Nix and home-manager". |
| | "Your policy as flake checks" | how-to | Split: "Turn a policy stage into flake checks". The IFD trade-off paragraph is explanation; link to ADR 0007. |
| | "The git hooks" | how-to + explanation | Install steps go to "Gate a plain git repository"; the reasons for absolute paths and fallbacks go to explanation. |
| | "The jj aliases", "Nushell completions" | how-to | Split: "Install the jj aliases and Nushell completions". |
| `docs/config.md` | skeleton, "Check keys" table, "Commands" forms, "Filesets", "Formatters" | reference | One page: `jj-vet.toml`. |
| | "The toolchain" | how-to + reference | How-to "Run checks in a Nix devShell"; the key itself stays in reference. |
| | "Stages", `scope` is not a statement about history, "The same file under git" | explanation | Split: "Stages and scope". |
| `docs/commands.md` | flags and behaviour per command | reference | Keep, minus "Tugging". |
| | "Tugging" (long rationale) | explanation | Split into its own page. |
| `docs/git.md` | the command block, "The two hooks" | how-to | "Gate a plain git repository". |
| | "How it works", "What it leaves in your repository" | explanation | Join with `design.md` "Why a git repository is still a jj repository". |
| | the `commit-msg` leakiness table | explanation | Keep with the hooks rationale. |
| | "What differs from the jj side" | reference | Own page: "Differences under git". |
| `docs/github-actions.md` | opening, "Depth" | how-to | "Run jj-vet on GitHub Actions". |
| | "One job per check" | how-to | Own page. |
| | "Inputs" table, outputs | reference | Own page: "Action inputs and outputs". |
| | "The stage is `ci`", "Strict by default", "What stays in the workflow, on purpose" | explanation | Merge into "Stages and scope" or a "Why the action is shaped this way" page. |
| `docs/design.md` | all of it | explanation | Split by heading into four short pages: why publication is the gate; the git shadow repository; how a run works (materialisation, failure, output, cache); what it does not do. |
| `docs/adr/0001..0007` | decisions and consequences | explanation | See below. |
| `CONTEXT.md` | glossary | reference | See below. |
| `examples/*.jj-vet.toml` | two worked policies | reference | Show on one "Examples" page; keep the files as the source. |
| (none) | | tutorial | New: "Your first gate". |

The tutorial is the one missing kind. It would walk one learner through a fresh
jj repository: `jj-vet init`, add one check, see it pass, break it, see `jj push`
refuse, fix, publish. Its content is a rearranged README "Quick start", but a
tutorial has to be run end to end by someone other than its author before it is
published, since the kind's one hard rule is reliability. Diátaxis says not to
create empty sections; do not publish a Tutorials section until that page
exists.

Where the two odd documents go (a judgement call; Diátaxis is silent):

- **ADRs: publish, as explanation.** They record why the tool is the way it is,
  which is what the explanation page says that kind is for. `docs/git.md`
  already links to ADR 0005 by relative path. Group them under "Decisions"
  with the existing numbering. They are 0.9 to 2.1 kB each.
- **`CONTEXT.md`: publish, as a reference glossary.** The docs already use its
  terms (policy, check, stage, gate, toolchain), and a reader meets them before
  they meet the config reference. Its "Avoid" lines are written for authors, not
  readers; either keep them (they read as usage notes) or have the site page
  drop them. The file stays at the repository root as the single source.

## 2. Static site generator

### Method and what could not be checked

Versions come from the release feeds of each project (GitHub releases API,
npm registry) read on 2026-12-02. nixpkgs versions come from
`nix eval --raw github:NixOS/nixpkgs/<rev>#<attr>.version` with the revision
above.

Real sites were built only for Hugo with Hextra and for Zensical. Starlight,
VitePress and Docusaurus are not packaged in nixpkgs and were not built; what
is said about them comes from their documentation and package metadata.

### Maintenance status and Nix packaging

| Generator | Latest release (date) | Status, from the project's words or releases | In nixpkgs unstable | Build needs network? |
| --- | --- | --- | --- | --- |
| Zensical | 0.1.4 (2026-11-27); 0.1.0 on 2026-11-05 | MIT, built by the Material for MkDocs team, active (last push 2026-12-01). The team's post says 0.1 begins "a dependable release line" and that Material's critical maintenance continues through 2027-05-05 (https://squidfunk.github.io/mkdocs-material/blog/2025/11/05/zensical/, "October 2026 update"). Roadmap lists versioning and many plugin replacements as not yet done (https://zensical.org/roadmap/). | `zensical` 0.1.4, matches upstream | No for a build on macOS outside the sandbox. Inside the sandbox on aarch64-darwin it produced an empty site (below). |
| Material for MkDocs | 9.8.2 (2026-11-19) | "Maintenance mode": feature development ended; only critical bugs and security fixes until 2027-05-05, "end of life" on that date, successor is Zensical (https://github.com/squidfunk/mkdocs-material and the post above). | `python3Packages.mkdocs-material` 9.7.7 (upstream is 9.8.2) | No |
| MkDocs | 1.6.1 (2024-08-30) | No release in 27 months; last push 2025-10-20 (GitHub API). The Material team's post of 2026-02-18 says 1.x updates are unlikely and that 2.0 drops plugins and moves config from YAML to TOML (https://squidfunk.github.io/mkdocs-material/blog/2026/02/18/mkdocs-2.0/). That is the competing project's account; I did not find a statement from MkDocs itself to confirm or refute it. | `mkdocs` 1.6.1 | No |
| mdBook | 0.5.4 (2026-07-06) | rust-lang organisation, regular releases | `mdbook` 0.5.4; `mdbook-linkcheck2` 0.13.0, `mdbook-admonish` 1.20.0, `mdbook-mermaid` 0.17.1. `mdbook-linkcheck` and `mdbook-alerts` were removed (incompatible with 0.5, and alerts built in). | No |
| Astro Starlight | 0.43.2 (2026-11-26); Astro 7.4.14 | MIT, active, pre-1.0 | Not packaged (`astro-language-server` only) | Yes by default (npm). Buildable in the sandbox with `buildNpmPackage` and an `npmDepsHash` (https://nixos.org/manual/nixpkgs/unstable/#javascript-buildNpmPackage); not tried. |
| VitePress | 1.6.4 stable (2025-08-05); 2.0.0-alpha.21 (2026-10-25) | Active, but every release since 1.6.4 is an alpha | Not packaged | Yes (npm), as for Starlight |
| Docusaurus | 3.10.2 (2026-07-10); 4.0.0-canary-7150 (2026-11-28) | MIT, active | Not packaged | Yes (npm) |
| Hugo | 0.171.0 (2026-11-30) | Apache-2.0, active | `hugo` 0.170.0 | No for the binary |
| Hextra (Hugo theme) | 0.13.0 (2026-09-29) | MIT; 12 releases since 2025-08-14; one author wrote 343 of the commits, next contributor 32 (GitHub contributors API). Minimum Hugo 0.146.0 (`theme.toml`). | Not in nixpkgs. Take it as a flake input (`flake = false`) pinned by `flake.lock`; its sources are on GitHub. | The theme fetches FlexSearch from a CDN during the build; see below. |
| Docsy (Hugo theme) | 0.18.1 (2026-11-01) | Apache-2.0, active (Google) | Not in nixpkgs | Install methods include npm and Hugo modules (https://www.docsy.dev/docs/get-started/); prerequisites not read in full |
| Sphinx + MyST | Sphinx 9.2.0 (2026-10-21); MyST-Parser 5.2.0 (2026-11-10) | Active | `sphinx` 9.1.0, `python3Packages.myst-parser` 5.1.0-unstable-2026-07-12, `sphinx-design` 0.7.0, `furo` 2025.12.19, `pydata-sphinx-theme` 0.20.0 | No |
| Jekyll | 4.4.1 (2025-01-29); repository still receiving commits (2026-10-13) | GitHub Pages' own gem set is `github-pages` 232, which pins Jekyll 3.10.0 (https://pages.github.com/versions.json). The action `actions/jekyll-build-pages` last released v1.0.13 on 2024-08-06. | `jekyll` 4.4.1, `rubyPackages.jekyll` 3.10.0 | No |

The tested Zensical sandbox result: with `zensical` from nixpkgs in a
`stdenvNoCC.mkDerivation` and `--option sandbox true`, `zensical build --clean`
printed "Build finished in 0.26s", emitted no warnings, and left `site/` empty.
The same derivation with `--option sandbox false` printed "17 issues found",
took 2.25 s, and produced the site. The same command outside Nix also worked.
Five variants were tried (removing `.cache`, touching the source files to a
current mtime, setting `HOME`, two logging attempts). The cause is not
established, and Linux, where the Nix sandbox differs, was not tested. CI would run on Linux,
so this may not transfer, but it is the one place where a generator built in
the sandbox behaved differently from the same generator outside it.

### Nushell highlighting

| Generator | Highlighter | Nushell lexer | Evidence |
| --- | --- | --- | --- |
| Zensical, MkDocs, Material | Pygments (via `pymdownx.highlight`); Zensical's docs call it "the recommended highlighter" (https://zensical.org/docs/authoring/code-blocks/) | No | `pygmentize -L lexers` from Pygments 2.21.0 (nixpkgs, released 2026-08-17) lists no Nushell lexer. Open request https://github.com/pygments/pygments/issues/2952 (2025-08-20) and open PR https://github.com/pygments/pygments/pull/3263 "Add a lexer for Nushell" (2026-08-18, no comments). Tested here: a `nushell` fence built with Zensical 0.1.4 renders as plain `<pre><code>`, with no warning. |
| Sphinx + MyST | Pygments ("Syntax highlighting is provided by Pygments"; the docs say to pin Pygments because the alias list depends on its version) (https://www.sphinx-doc.org/en/master/usage/restructuredtext/directives.html) | No | Same Pygments 2.21.0. When highlighting fails the block is left unhighlighted, per the same page. |
| Hugo (Hextra, Docsy) | Chroma | Yes, alias `nu` only | `lexers/embedded/nu.xml` in https://github.com/alecthomas/chroma (v3.1.0, 2026-11-29) names the lexer "Nu", alias `nu`, filename `*.nu`. Which Chroma version Hugo 0.170.0 embeds: not established. Tested here with Hugo 0.170.0: a `nu` fence is highlighted (keyword and variable classes); a `nushell` fence is not. |
| Starlight | Expressive Code, which uses Shiki by default (https://expressive-code.com/key-features/syntax-highlighting/) | Yes, `nushell` and `nu` | `@shikijs/langs` 4.6.0 (the Shiki release of 2026-11-02) contains `nushell.mjs` and `nu.mjs` ("Alias nu for nushell"). Tested here: Shiki 4.6.0 tokenises a Nushell sample into five colours. The grammar is TextMate; how well it follows recent Nushell syntax was not assessed. |
| VitePress | Shiki (https://vitepress.dev/guide/markdown) | Yes, as above | Same package. |
| Docusaurus | Prism via prism-react-renderer (https://docusaurus.io/docs/markdown-features/code-blocks) | No | Prism's language list (https://prismjs.com/#supported-languages) has no Nushell. Docusaurus documents swizzling `prism-include-languages` to add a hand-written definition. |
| mdBook | highlight.js 10.1.1, bundled | No | The bundled file registers 48 languages (apache to yaml) and none is Nushell; `theme/highlight.js` can be replaced (https://rust-lang.github.io/mdBook/format/theme/syntax-highlighting.html). highlight.js's third-party language list has no Nushell entry (https://github.com/highlightjs/highlight.js/blob/main/SUPPORTED_LANGUAGES.md). A grammar would have to be written. |
| Jekyll | Rouge 5.1.0 (2026-08-06) | No | No `nu` or `nushell` file in `lib/rouge/lexers/`. GitHub Pages' gem set pins Rouge 3.30.0. |

A label detail that affects the docs: GitHub's linguist lists Nushell with
extension `.nu`, aliases `nu-script` and `nushell-script`, and no plain `nu`
alias (https://github.com/github-linguist/linguist/blob/main/lib/linguist/languages.yml).
The docs write ```` ```nushell ````. Chroma knows `nu`, not `nushell`. Shiki
knows both. So under Hugo the existing label is not highlighted, and renaming
the fences to `nu` might stop GitHub highlighting them (not tested). A language
specific code-block render hook fixes it without touching the Markdown. Tested
here, `layouts/_markup/render-codeblock-nushell.html` containing
`{{ transform.Highlight .Inner "nu" .Options }}` made `nushell` fences
highlight under Hextra 0.13.0. The hook replaces the theme's own code-block
partial for that language, so the copy button the theme adds to other blocks
would need reproducing, which was not done.

### Features, link handling and deployment

| Generator | Search | Admonitions and tabs | Versioning | Relative `.md` links (what the docs use) | Link checking | Deploys to Pages |
| --- | --- | --- | --- | --- | --- | --- |
| Zensical | Built in, client-side, works offline (https://zensical.org/docs/setup/search/) | `admonition` extension; content tabs (Material features) | Planned, no status (https://zensical.org/roadmap/); the compatibility page leaves mike unaddressed | Resolved; unresolved ones warn "page does not exist" (tested here); `--strict` aborts on warnings | `zensical build --strict` | `pip install zensical`, then the Pages actions (https://zensical.org/docs/publish-your-site/) |
| Material / MkDocs | Built in, client-side | Built in | Third-party `mike`, by a separate maintainer, deploying each version to a subdirectory (https://squidfunk.github.io/mkdocs-material/setup/setting-up-versioning/) | Resolved; `validation.links.not_found` default `warn`, anchors default `info`, unrecognised links left as written (https://www.mkdocs.org/user-guide/configuration/) | `--strict` | as above |
| mdBook | Built in (elasticlunr, client-side; file `searcher/elasticlunr.min.js`) | GitHub-style `> [!NOTE]` alerts on by default; no tabs (https://rust-lang.github.io/mdBook/format/markdown.html) | None | `.md` links become `.html` (same page) | `mdbook-linkcheck2` (packaged) | Official starter workflow exists (https://github.com/actions/starter-workflows/tree/main/pages) |
| Starlight | Pagefind, no configuration (https://starlight.astro.build/guides/site-search/) | Four aside types; `Tabs` component needs MDX (https://starlight.astro.build/components/tabs/) | Community plugin `starlight-versions` (https://starlight.astro.build/resources/plugins/) | Docs show only root-relative links such as `/getting-started/`; relative `.md` links are not documented as supported (not established whether they work) | Community plugin `starlight-links-validator` | Astro starter workflow exists |
| VitePress | Built in local search (MiniSearch, in-browser index) (https://vitepress.dev/reference/default-theme-search) | `:::` containers, GitHub alerts, `::: code-group` tabs (https://vitepress.dev/guide/markdown) | No documented feature | `.md` and `.html` extensions work; extensionless recommended (https://vitepress.dev/guide/routing) | Dead internal links fail the build by default (`ignoreDeadLinks: false`) (https://vitepress.dev/reference/site-config) | Manual workflow |
| Docusaurus | No first-party local search: Algolia DocSearch is the official option, local search is by community plugins (https://docusaurus.io/docs/search) | Admonitions and tabs built in (not re-checked) | Built in: `docs:version`, a snapshot folder per version; the docs advise it for "high-traffic and rapid changes" and under ten versions (https://docusaurus.io/docs/versioning) | Relative `.md` paths recommended (same page) | Broken-link detection at build (not re-checked) | Manual workflow |
| Hugo + Hextra | Hextra's FlexSearch, offline, no Node (https://github.com/imfing/hextra README) | `callout`, `tabs`, `steps` shortcodes; GitHub-style alerts through `render-blockquote-alert.html` (tag v0.13.0) | None in Hugo or Hextra | Resolved to site URLs: `./git.md` became `/jj-vet/docs/git/` and `./git.md#what-differs-from-the-jj-side` kept its anchor (tested here). Links leaving the content tree (`../README.md`) stay as written and break. | Hugo's embedded link hook "does not log an error or warning if it cannot resolve a destination" (https://gohugo.io/render-hooks/links/). Hextra ships its own `render-link.html`; its behaviour on a broken link was not tested. `lychee` 0.24.2 is packaged and accepts `--offline --include-fragments`. | Hugo starter workflow exists |
| Sphinx + MyST | Built in, client-side JS | MyST directives; tabs through `sphinx-design` | None built in (not established which extension is current) | links to another `.md` file, with a `#fragment`, resolved, with `myst_heading_anchors` for fragment targets (https://myst-parser.readthedocs.io/en/latest/syntax/cross-referencing.html) | Built-in `linkcheck` builder (https://www.sphinx-doc.org/en/master/usage/builders/index.html) | Manual workflow |
| Jekyll | None built in | None built in | None | Needs Liquid `{% link %}`; plain `.md` links are not rewritten (from Jekyll's design; not re-checked here) | None | `actions/jekyll-build-pages` |

Findings that decided the choice:

1. **Highlighting.** Only Chroma (Hugo) and Shiki (Starlight, VitePress)
   highlight Nushell today. Pygments, Prism, highlight.js and Rouge do not.
   Pygments gaining a lexer would change this for Zensical, MkDocs and Sphinx;
   the pull request has been open since 2026-08-18 without review comments.
2. **Nix.** Hugo is one packaged binary and Hextra is a pinned source tree, so
   the site is a plain `stdenv.mkDerivation`, built here with
   `--option sandbox true`. The one obstacle is Hextra's FlexSearch download:
   `layouts/_partials/scripts/search.html` calls `resources.GetRemote` on
   `cdn.jsdelivr.net`, and the sandbox build failed with "no such host". The
   theme exposes `params.search.flexsearch.js` for a local file; with that set
   to a vendored `flexsearch.bundle.min.js` (fetched by `fetchurl`, version
   0.8.143, the one Hextra requests) the sandbox build succeeded. Starlight,
   VitePress and Docusaurus need an npm dependency tree: workable under Nix
   through `buildNpmPackage`, but a lockfile and a hash to maintain, and Node in
   the closure.
3. **Titles and ordering.** MkDocs-family generators read the first heading and
   take the order from the config, so the docs need no change. Hugo does not:
   in the test build every sidebar entry was its file name ("install.md",
   "config.md") until a `title` is given. Hextra also orders by `weight`. So
   each page gains a few lines of front matter. How GitHub displays front
   matter at the top of a `.md` file: not established here, and it affects the
   "reads on GitHub as it stands" property. The alternative is to generate the
   front matter inside the Nix derivation from each file's first heading; that
   keeps the sources clean and adds a small script to maintain.
4. **Links leaving the content tree.** Whatever the generator, links such as
   `../README.md`, `../examples/rust.jj-vet.toml` and `../.github/workflows/ci.yml`
   leave `docs/` and will not resolve on the site (Zensical warned on them;
   Hugo left them as written). They need to become absolute repository URLs, or
   the pages they point at need to move inside the content tree.

### GitHub Pages deployment

The Pages settings of the repository, read through the API: `build_type`
`workflow`, URL `https://renman-ymd.github.io/jj-vet/`, HTTPS enforced. The
`github-pages` environment exists with a custom branch policy that allows only
`main` (`gh api repos/renman-ymd/jj-vet/environments/github-pages/deployment-branch-policies`).
A deployment from a tag or a pull-request branch would be rejected under that
policy unless it is changed.

Current actions, from their repositories on 2026-12-02:

| Action | Latest major (release date) | Runtime | Notes |
| --- | --- | --- | --- |
| `actions/configure-pages` | v6 (v6.0.0, 2026-03-25) | node24 | Enables Pages and outputs `base_url`, `origin`, `host`, `base_path`. Its generator-specific configuration covers only nuxt, next, gatsby and sveltekit. Optional here: Pages is already enabled and there is no custom domain, so `baseURL` can be fixed in the Hugo config. |
| `actions/upload-pages-artifact` | v5 (v5.0.0, 2026-04-10) | composite, calls `actions/upload-artifact` v7.0.0 | Input `path` (default `_site/`), `name` (default `github-pages`), `retention-days`, `include-hidden-files`. The artifact must be one gzip containing one tar, under 10 GB (1 GB officially), with no symbolic or hard links and only files and directories. |
| `actions/deploy-pages` | v5 (v5.0.1, 2026-09-01) | node24 | Outputs `page_url`. Needs `pages: write` and `id-token: write`, and should target the `github-pages` environment. |

GitHub's own page on custom workflows
(https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages)
still shows `configure-pages@v5`, `upload-pages-artifact@v4` and
`deploy-pages@v4`; the repositories are ahead of that page. Zensical's
publishing page already uses v6, v5 and v5 together with `actions/checkout@v7`.
`actions/checkout` is at v7.0.1 (2026-07-20); this repository's `ci.yml` uses v5.

The permissions the README of `deploy-pages` requires for the deploy job:
`pages: write` and `id-token: write` (the OIDC token lets the Pages API check
the run's branch against the environment rules); `contents: read` for checkout.
The `environment` block should be `name: github-pages` with `url:` set to
`${{ steps.deployment.outputs.page_url }}`. The README recommends a separate
deploy job with `needs: build`. The Hugo starter workflow
(https://github.com/actions/starter-workflows/blob/main/pages/hugo.yml) adds a
`concurrency` group `pages` with `cancel-in-progress: false`.

A Nix build adds one thing to the standard shape: the store output is a
symlink to a read-only store path, and Nix may deduplicate files with hard
links, both of which the artifact rules forbid. Copy the result to a fresh
directory first (`cp -rL --no-preserve=mode result/ _site`) and upload that.
Not run here.

Sketch, not tested:

```yaml
name: Docs
on:
  push:
    branches: [main]
  workflow_dispatch:
permissions:
  contents: read
concurrency:
  group: pages
  cancel-in-progress: false
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      # The same pinned commit ADR 0006 and ci.yml use for install-nix-action.
      - uses: cachix/install-nix-action@382a9ed9481c7c1f94f68b72ef105b3417c73877
      - run: nix build .#docs
      - run: cp -rL --no-preserve=mode result/ _site
      - uses: actions/upload-pages-artifact@v5
        with:
          path: _site
  deploy:
    needs: build
    runs-on: ubuntu-latest
    permissions:
      pages: write
      id-token: write
    environment:
      name: github-pages
      url: ${{ steps.deployment.outputs.page_url }}
    steps:
      - id: deployment
        uses: actions/deploy-pages@v5
```

For comparison, a Python generator would replace the Nix steps with
`actions/setup-python` and `pip install`, as Zensical's own page does, and the
repository's ADR 0001 position (Nix optional for users) is not affected since
this is the maintainers' build.

### Versioning: are per-version builds needed?

Not now, for four reasons from the repository:

- The tags are `v1.x` (the product when it was named jj-ci) and `v2.x`. The
  action is consumed as `renman-ymd/jj-vet@v2`. A reader on the current major
  needs the current docs; a v1 reader is on a differently named product with a
  differently named policy file (`jj-ci` before commit `73f84331`).
- The version floors that docs state (jj 0.44, Nushell 0.115, the latest
  Nushell release and the two minors before it) move with releases of other
  tools, not with jj-vet's major version. A per-major docs build would not
  track them.
- The `github-pages` environment only accepts deployments from `main`.
- v1 documentation remains readable at the `v1.2.1` tag, rendered by GitHub.

What would change this: two majors maintained in parallel with different
behaviour. Then Docusaurus has the only built-in mechanism of the generators
compared; Material has `mike` (third party; it deploys to a branch, which does
not fit a `workflow` Pages source without building every version in one run);
Zensical lists versioning as planned; for Hugo the route would be one Nix
derivation per tag assembled under subdirectories of one artifact, which was
not tried. The action reference page can state "since v2" next to an input in the
meantime.

## 3. Recommendation

**Framework: Diátaxis. Generator: Hugo with the Hextra theme.**

Reasons, in the order of the criteria:

1. **Nushell highlighting.** Hugo's Chroma has a Nushell lexer; the other
   Nix-friendly generators (Zensical, MkDocs, Sphinx, mdBook) do not, and their
   highlighters have no Nushell lexer to enable. Starlight and VitePress do
   have it, through Shiki, but need Node and an npm dependency tree in Nix.
2. **Nix.** `hugo` is in nixpkgs unstable at 0.170.0. Hextra 0.13.0 is a pinned
   flake input. The converted docs built with `nix build --option sandbox true`
   after vendoring FlexSearch. The docs build fits the existing flake
   (`packages.docs`, plus a `checks.docs` entry that `nix flake check` and the CI
   `flake` job already run) and the existing `.#ci` devShell can carry `hugo`
   for a local `jj-vet` check.
3. **Existing links.** `./git.md#anchor` links resolve under Hextra (tested), so
   `scripts/check-links.nu` and GitHub rendering keep working on the same
   source.
4. **Features at 15 to 25 pages.** Sidebar navigation, offline search, alerts,
   tabs and a table of contents come with Hextra.

Costs, all tested or traced above: front matter for titles and order;
`layouts/_markup/render-codeblock-nushell.html` to map `nushell` to Chroma's
`nu`; a vendored FlexSearch file with `params.search.flexsearch.js` set; links
that leave `docs/` rewritten to repository URLs; a theme maintained mostly by
one person (343 of the commits), which `flake.lock` makes a pin rather than a
moving dependency; and Hugo's 0.x version numbers, so bump `hugo` and Hextra
together and rebuild in CI.

**Runner-up: Zensical.** No front matter, titles from headings, config in one
`zensical.toml`, packaged, search and admonitions built in. It loses on two
facts: no Nushell lexer in Pygments, and the empty-output result in the Nix
sandbox on darwin. Choose it instead if the Pygments pull request (3263) merges
and reaches nixpkgs, or if a Pygments lexer plugin is written and maintained
here, and the sandbox behaviour is explained or does not occur on
Linux. Its roadmap also lists versioning as unbuilt.

**What would change the decision:**

- A Nushell lexer in Pygments, or a decision to treat Nushell blocks as plain
  text: Zensical becomes the better fit, because it removes the front matter.
- Willingness to carry Node in Nix: Starlight is then a stronger alternative
  to Hextra, with better built-in components and Shiki's Nushell grammar, but
  its relative `.md` links are not documented and its tabs need MDX, which GitHub
  does not render.
- A second supported major with different docs: reconsider Docusaurus, or plan
  the per-tag Hugo build.
- Hextra becoming unmaintained: Hugo with Docsy, or a small local theme, are the
  Hugo-side fallbacks; neither was evaluated further.

### Directory layout and navigation

```
README.md                      GitHub landing page, links to the site
CONTEXT.md                     glossary source (mounted into the site)
hugo.yaml                      baseURL, theme, search.flexsearch.js, mounts
nix/docs.nix                   stdenv.mkDerivation: hugo + hextra + flexsearch
layouts/_markup/render-codeblock-nushell.html
docs/
  _index.md                    overview, four doors
  tutorials/first-gate.md      new
  how-to/
    install.md
    install-with-nix.md
    flake-checks.md
    gate-a-git-repository.md
    jj-aliases-and-completions.md
    run-on-github-actions.md
    one-job-per-check.md
    nix-devshell-toolchain.md
  reference/
    policy.md                  jj-vet.toml keys, commands forms, filesets, formatters
    commands.md
    action.md                  inputs and outputs
    nix-outputs.md
    git-differences.md
    requirements.md
    glossary.md                from CONTEXT.md
    examples.md
  explanation/
    why-publication-is-the-gate.md
    git-shadow-repository.md
    how-a-run-works.md
    stages-and-scope.md
    tugging.md
    what-it-does-not-do.md
    prior-art.md
    decisions/                 ADR 0001 to 0007, numbering kept
examples/                      unchanged
scripts/check-links.nu         unchanged
```

Navigation is the four sections in the order Tutorials, How-to, Reference,
Explanation, with Decisions as a subsection of Explanation. That is about 26
pages with the ADRs, which a Hextra sidebar holds without nesting beyond two
levels. Create the Tutorials entry only when `first-gate.md` exists.

The docs build becomes a check in `jj-vet.toml`, named something other than the
existing `docs` link check (for instance `site`). Two ways, neither tried:
a flake check built by `nix flake check` (already part of CI's `flake` job), or
`hugo` added to the `ci` devShell's `packages` and run as a check. The policy
names one `toolchain`, so the second adds Hugo to the devShell that every check
already uses. Under ADR 0006 and `docs/config.md`, a flake in a jj repository
without `.git` copies `.jj/` into the store, which is why the flake build is the
more natural fit for CI than a check run through `jj run`.

## Not established

- Why Zensical 0.1.4 produced an empty site in the Nix sandbox on
  aarch64-darwin, and whether it does on Linux.
- Whether a custom Pygments lexer for Nushell would work in Zensical through the
  Pygments plugin entry-point mechanism. Not tested.
- How GitHub displays YAML or TOML front matter at the top of a `.md` file.
- Whether GitHub highlights a `nu` fence; linguist lists no such alias.
- Which Chroma version Hugo 0.170.0 embeds.
- How well the Shiki Nushell grammar follows current Nushell syntax.
- Hextra's behaviour on a broken internal link.
- Whether relative `.md` links work in Starlight.
- Any Nix build of Starlight, VitePress or Docusaurus.
- Docusaurus's admonitions, tabs and broken-link detection, and Sphinx's
  versioning extensions, which were not re-read.
- The state of MkDocs 2.0 from MkDocs's own sources. Everything above comes from
  the Material for MkDocs team.
- Whether a `jj run` copy can run `nix build` for the docs check.

## Sources

Framework
- https://diataxis.fr/ , /start-here/ , /compass/ , /tutorials/ , /how-to-guides/ , /reference/ , /explanation/ , /how-to-use-diataxis/ , /colophon/
- https://github.com/evildmp/diataxis-documentation-framework
- https://docs.divio.com/documentation-system/
- https://www.thegooddocsproject.dev/ , https://www.thegooddocsproject.dev/template , https://gitlab.com/tgdp/templates
- https://docs.oasis-open.org/dita/dita/v1.3/os/part2-tech-content/dita-v1.3-os-part2-tech-content.html and `.../langRef/technicalContent/{concept,task,reference}.html`
- https://everypageispageone.com/the-book/

Generators
- Zensical: https://zensical.org/docs/get-started/ , /docs/authoring/code-blocks/ , /docs/setup/search/ , /docs/publish-your-site/ , /docs/compatibility/mkdocs/ , /roadmap/ ; https://github.com/zensical/zensical (releases v0.1.0 to v0.1.4)
- Material for MkDocs: https://github.com/squidfunk/mkdocs-material (releases 9.8.2, 9.8.1, 9.8.0); https://squidfunk.github.io/mkdocs-material/blog/2025/11/05/zensical/ ; https://squidfunk.github.io/mkdocs-material/blog/2026/02/18/mkdocs-2.0/ ; https://squidfunk.github.io/mkdocs-material/setup/setting-up-versioning/
- MkDocs: https://github.com/mkdocs/mkdocs (release 1.6.1); https://www.mkdocs.org/user-guide/configuration/
- mdBook: https://github.com/rust-lang/mdBook (v0.5.4; `guide/src/format/theme/syntax-highlighting.md` and `crates/mdbook-html/front-end/js/highlight.js` at that tag); https://rust-lang.github.io/mdBook/format/markdown.html
- Starlight: https://starlight.astro.build/guides/authoring-content/ , /guides/site-search/ , /components/tabs/ , /resources/plugins/ ; https://github.com/withastro/starlight ; npm `@astrojs/starlight`, `astro`
- Expressive Code: https://expressive-code.com/key-features/syntax-highlighting/
- Shiki: https://github.com/shikijs/shiki ; npm `@shikijs/langs@4.6.0` (files `dist/nushell.mjs`, `dist/nu.mjs`)
- VitePress: https://vitepress.dev/guide/markdown , /guide/routing , /reference/site-config , /reference/default-theme-search ; npm `vitepress`
- Docusaurus: https://docusaurus.io/docs/markdown-features/code-blocks , /docs/search , /docs/versioning ; npm `@docusaurus/core`
- Prism: https://prismjs.com/#supported-languages
- Hugo: https://gohugo.io/render-hooks/links/ ; https://github.com/gohugoio/hugo (v0.171.0)
- Chroma: https://github.com/alecthomas/chroma (v3.1.0; `lexers/embedded/nu.xml`)
- Hextra: https://github.com/imfing/hextra (v0.13.0: `theme.toml`, `layouts/_partials/scripts/search.html`, `layouts/_markup/`), https://imfing.github.io/hextra/docs/getting-started/
- Docsy: https://github.com/google/docsy (v0.18.1), https://www.docsy.dev/docs/get-started/
- Sphinx: https://www.sphinx-doc.org/en/master/usage/restructuredtext/directives.html , /usage/builders/index.html ; MyST: https://myst-parser.readthedocs.io/en/latest/syntax/cross-referencing.html
- Pygments: https://github.com/pygments/pygments (release 2.21.0; issue 2952; pull request 3263)
- Rouge: https://github.com/rouge-ruby/rouge (v5.1.0, `lib/rouge/lexers/`)
- highlight.js: https://github.com/highlightjs/highlight.js/blob/main/SUPPORTED_LANGUAGES.md
- Jekyll: https://github.com/jekyll/jekyll (v4.4.1); https://pages.github.com/versions.json
- GitHub linguist: https://github.com/github-linguist/linguist/blob/main/lib/linguist/languages.yml (entry `Nushell`)
- nixpkgs: revision `19160084b0cc42000496021458929aa1b5c34f81`; https://nixos.org/manual/nixpkgs/unstable/#javascript-buildNpmPackage ; `pkgs/by-name/ze/zensical/package.nix`
- lychee: https://github.com/lycheeverse/lychee (0.24.2)

GitHub Pages
- https://github.com/actions/configure-pages (v6.0.0, README, `action.yml`)
- https://github.com/actions/upload-pages-artifact (v5.0.0, README, `action.yml`)
- https://github.com/actions/deploy-pages (v5.0.1, README, `action.yml`)
- https://github.com/actions/checkout (v7.0.1)
- https://github.com/actions/starter-workflows/tree/main/pages (`hugo.yml`)
- https://github.com/actions/jekyll-build-pages (v1.0.13)
- https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages
- https://github.com/cachix/install-nix-action (v32.1.0, commit `382a9ed9481c7c1f94f68b72ef105b3417c73877` as pinned in ADR 0006)
- Repository state: `gh api repos/renman-ymd/jj-vet/pages`, `.../environments`, `.../environments/github-pages/deployment-branch-policies`
