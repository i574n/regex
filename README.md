# regex

Regular expressions as typed automata. Several engines answer the same question, and their answers are checked against
each other and against the Rust `regex` crate. No engine is trusted on its word: whichever one disagrees gets dragged
into the light until the counterexample is found.

## Engines (`lib/`)

| module | what it computes |
| --- | --- |
| `regex_syntax` | the syntax tree, with intersection and complement; counted repetition is one node (`[a-z]{1,1000}` is never unrolled) |
| `regex_nullable` | nullability with typed evidence |
| `regex_derivative` | Brzozowski derivatives, one per code point, similarity-normalized |
| `regex_dfa` | the eager DFA over the pattern's code-point classes, capped at 10000 states or 2 MB of table with a typed refusal |
| `regex_minimal` | the minimal DFA by partition refinement |
| `regex_certificate`, `regex_cert_file` | a distinguishing word per pair of minimal states, replayed on the derivative matcher, and its file form |
| `checked_dfa` | a DFA table read back with typed refusals for malformed tables |
| `regex_language` | a reference semantics: the end positions a pattern reaches, with intersection and complement as set operations on them |
| `regex_reverse` | the reversed expression, for finding where matches start |
| `regex_spans_first` | leftmost-first match spans (the first alternative wins, as in Perl and Rust) |
| `regex_prefilter` | the literals a match must contain, each requirement certified |
| `regex_utf8`, `regex_bytes`, `regex_table` | code points to UTF-8 byte ranges, the byte-level expression, and its transition table |
| `regex_rust*` | the Rust `regex` syntax: lexer, classes, parts, printer, and agreement with the crate |
| `regex_unicode_properties`, `regex_unicode_tables` | general categories (letter, mark, number, punctuation, symbol, separator and their subcategories) and the Latin, Greek, Cyrillic, Han, Arabic and Hebrew scripts |
| `regex_xsd` | the XSD dialect (implicit anchoring, literal `^` and `$`, class subtraction, blocks) with typed refusals |

## Apps and packages

- `apps/regex_laws`: the laws and agreement checks: Antimirov partial derivatives with their size bound, all engines on
  a seeded corpus and on each shortest accepted word with its one-symbol mutations, a lazy DFA, and the bench arms.
- `apps/bench`: the benchmark, written to `apps/bench/report.html`.
- `apps/precomputed`: DFA tables emitted ahead of time; the build regenerates them and stops if the committed copy is stale.
- `apps/ssv_video`: writes the frames of `lib/rx_ssv_frame` (`SSV_WIDTH` x `SSV_HEIGHT`) to `SSV_FRAMES_OUT` as a reel.
- `lib/rx_*`: the 32 units the engines compile to as Rust, one crate each.

## Build

```powershell
pwsh scripts/init.ps1    # links deps/spiral to a sibling spiral checkout, cloning it when missing
pwsh build.ps1           # the Spiral test cells over lib/ and apps/regex_laws, then every package and app to Rust
```

The build prints `REGEX-OK` at the end. It also checks that `apps/precomputed` matches its emitter and that no generated
Rust file is over 1000 lines.

## Honest limitations

- The full build stops today at the 1000-line check: `apps/bench/bench.rs` is 5,752 generated lines (not committed).
  Splitting the bench into crates is the open work.
- "Certified" means checked per automaton by a second engine, not proved: there is no Lean checker yet.
- Benchmarks are ratios inside one job against the minimal DFA, with an A/A control: a table whose A/A median leaves
  0.95 to 1.05 prints VOID. The Rust `regex` crate runs on the same inputs as an oracle (counts must match) and as a
  second baseline. Wall time, not CPU time, and no claim of speed yet.
- No captures or lookaround: spans give where a match is, not its groups.
- The XSD front end has not been checked against a real schema corpus yet; a parity run against .NET is under way.
- One maintainer, with AI agents writing most of the code.

## License

[GNU AGPL v3](LICENSE), like the rest of the i574n repositories.
Benchmarks: <https://i574n.github.io/regex/bench/report.html>.
