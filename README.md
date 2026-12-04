# Ink web runtime

Ordinary Ink definitions for the developing web-language compiler stack.
The package exports filesystem paths to its included Ink sources. Frontends
import those definitions; target lowerings do not recognize application libraries.

`runtimeFile('css-numeric-range.ink')` and `css-numeric-units.ink` supply ordinary
literal range predicates and unit scales for the generic value-grammar engine.
Decimal/rational comparisons preserve precision; cross-radian comparisons have
an explicit finite binary64 method. Context-dependent conversions remain
unsupported. The selected endpoint-order law is reusable against
the consuming grammar definition; it does not prove numeric arithmetic or full
CSS/source equivalence.

The optional `@ink/web-runtime/css-math` subpath supplies `captureMath` and
`cssMathIdentity`. It runs the ordinary calculation parser/type kernel and
returns source coordinates, calculation trees and exact signed-magnitude
dimension exponents. `percentageBasis` declares the host's percentage context.
The ordinary `css-value-primitives.ink` matcher can retain calculation trees,
range annotations and integer-rounding obligations with `match_context`.
Eligibility does not evaluate or clamp the expression. Missing context remains
Unsupported. The optional `css-math/laws` view checks one hint-compatibility
invariant against the consuming core; it does not prove full math semantics.

The optional `@ink/web-runtime/css` subpath supplies `captureCSS`, `preprocessCSS`
and `serializeCSSTokens`. These run a pinned existing generic JavaScript lowering
of the included ordinary Ink CSS libraries. `cssSyntaxIdentity` records its
source/compiler/core/artifact identities. Root path imports do not load this
kernel. Input/output profiles, budgets and typed DTO validation are explicit;
no VM/World/Machine wire state is exposed.

`document.ink` represents parsed HTML data and queries. `dom-tree.ink` adds owned
tree insertion/removal/replacement/adoption, cloning/import and template inert
ownership. Creation takes validated names/data. These are partial ordinary Ink
kernels. Ordinary JavaScript Node/Document/Fragment and Element attribute
bindings cover selected methods, ordered argument conversion and private
exception brands. Complete interfaces, observers, live ranges/collections,
shadow DOM, custom-element and element-specific state hooks remain open.

`dom-attributes.ink` supplies ordered attribute value-record reads, writes,
removal and toggling, including HTML case folding, namespace validation and
prefix preservation. `dom-names.ink` follows current DOM attribute-local-name and namespace-prefix
validation; element creation still takes validated names.
`dom-character-data.ink` supplies UTF-16 edits/substring, text setters,
splitText, wholeText and normalization. Mutation observers/ranges, Trusted Types,
attribute/parent reaction hooks, PI attribute maps and complete WebIDL bindings
remain open. Current-standard behavior has explicit recorded Chrome differences;
these libraries do not establish full engine compatibility.

`css-selectors.ink` evaluates static selector programs with specificity.
`css-stylesheet.ink` collects matched raw syntax candidates and keeps them in a
different type from eligible cascade declarations. `css-cascade.ink` orders
already eligible, validated and expanded declarations by origins, importance,
contexts, attachment, layers, specificity, scope proximity and source order.
`css-components.ink`, `css-custom-properties.ink` and `css-custom-style.ink`
implement a scoped unregistered custom-property path with inherited computed
tokens, guarded substitution and defaulting/rollback. `css-codepoints.ink` and
`css-lexer.ink` supply default runtime tokenization with explicit current/legacy
character profiles. `css-serialization.ink` round-trips semantic token streams;
`css-frontend.ink` supplies the small typed DTO bridge used by frontends.
`css-parser.ink` preserves original/normalized source, comment gaps and component
boundaries with EOF recovery. `css-rules.ink` traverses nested rule/declaration
content through explicit ordinary grammar requests; complete production context
validation remains separate.

`@ink/web-runtime/css-unicode-range` supplies `captureUnicodeRanges` and
`serializeUnicodeRanges` through a separate ordinary Ink kernel. It implements
the Unicode font descriptor grammar, original source spans and interval output.
The optional JSON export `@ink/web-runtime/css-unicode-range/laws` supplies its
checked source-bound numeric bounds law closure for the existing generic checker.
The checker must bind it to the actual imported definitions; this one invariant
does not prove the full parser or source translation.

`css-entries.ink` adds strict declaration/rule and comma-list entry points;
`css-font-face.ink` reparses original Unicode descriptor source in its context.
`css-declaration-block.ink` owns ordered longhands, priorities, logical-group
mutation and explicit grammar expansion requests. `css-declaration-value.ink`
captures value inputs without synthetic declaration concatenation.
`css-value-grammar.ink`, `css-value-primitives.ink` and
`css-property-grammar.ink` supply bounded definition matching, selected lexical/
identifier/scalar/unit predicates and CSS-wide whole-property alternatives.
Numeric ranges, typed math and specialized predicates remain explicit requests.
Live CSSOM bindings, canonical serialization and full property integration remain
open. The optional JSON exports `@ink/web-runtime/css-declaration-block/laws`
and `@ink/web-runtime/css-value-grammar/laws` supply the checked conflict-symmetry
and endpoint-order law closures. They require actual consumer definition-context
checking and do not prove the complete mutation/grammar/source pipeline.

General property grammar, shorthand/alias expansion, canonical CSSOM formatting,
complete original-text CSSOM behavior, parser context/descriptor handling, computed
styles, complete selectors/conditions and layout/paint remain open.

JavaScript execution remains partial. DOM, CSS layout/paint, arbitrary web
application support, complete standards conformance, source correspondence and
garbage collection remain unfinished. Publication does not establish those gates.

The local workspace links its runtime directory to the shared authored source.
The public repository contains the actual source files and installs independently.

Install this development library from `git+https://github.com/siliconjungle/ink-web-runtime.git`. Internal dependencies use full Git commit pins. An npm registry release and complete web-platform support are not implied.
