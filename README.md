# Ink web runtime

Ordinary Ink definitions for the developing web-language compiler stack.
The package exports filesystem paths to its included Ink sources. Frontends
import those definitions; target lowerings do not recognize application libraries.

JavaScript execution remains partial. DOM, CSS layout/paint, arbitrary web
application support, complete standards conformance, source correspondence and
garbage collection remain unfinished. Publication does not establish those gates.

The local workspace links its runtime directory to the shared authored source.
The public repository contains the actual source files and installs independently.

Install this development library from `git+https://github.com/siliconjungle/ink-web-runtime.git`. Internal dependencies use full Git commit pins. An npm registry release and complete web-platform support are not implied.
