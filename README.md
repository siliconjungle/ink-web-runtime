# Ink web runtime

Ordinary Ink definitions for the developing web-language compiler stack.
The package exports filesystem paths to its included Ink sources. Frontends
import those definitions; target lowerings do not recognize application libraries.

`document.ink` represents parsed HTML data and queries. `dom-tree.ink` adds owned
tree insertion/removal/replacement/adoption, cloning/import and template inert
ownership. Creation takes validated names/data. These are partial ordinary Ink
kernels; JavaScript DOM bindings, observers, live ranges/collections, shadow DOM,
custom-element and element-specific state hooks remain unimplemented.

`dom-attributes.ink` supplies ordered attribute value-record reads, writes,
removal and toggling, including HTML case folding, namespace validation and
prefix preservation. `dom-names.ink` follows current DOM attribute-local-name and namespace-prefix
validation; element creation still takes validated names.
`dom-character-data.ink` supplies UTF-16 edits/substring, text setters,
splitText, wholeText and normalization. Mutation observers/ranges, Trusted Types,
attribute/parent reaction hooks, PI attribute maps and JavaScript WebIDL bindings
remain open. Current-standard behavior has explicit recorded Chrome differences;
these libraries do not establish full engine compatibility.

JavaScript execution remains partial. DOM, CSS layout/paint, arbitrary web
application support, complete standards conformance, source correspondence and
garbage collection remain unfinished. Publication does not establish those gates.

The local workspace links its runtime directory to the shared authored source.
The public repository contains the actual source files and installs independently.

Install this development library from `git+https://github.com/siliconjungle/ink-web-runtime.git`. Internal dependencies use full Git commit pins. An npm registry release and complete web-platform support are not implied.
