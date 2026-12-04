module Ink.Web.CSSMathFrontend;
import "css-math-parser.ink" as math;
import "css-math-types.ink" as types;
import "css-value-grammar.ink" as grammar;
import "css-parser.ink" as parser;
import "css-lexer.ink" as lexer;
import "css-components.ink" as components;

// A JSON-safe typed data boundary. Signed exponents use explicit magnitudes;
// no JavaScript Number conversion of arbitrary Int or raw VM state is involved.
// Only parser-produced trees are described here. Source recapture binds emitted
// graphs; this encoder is not an external graph/source-equivalence validator.
record Power { negative:Bool, magnitude:u32, }
record Signature { powers:List<Power>, hint:u32, }
record Powers { values:List<Power>, valid:Bool, }
record Node { kind:u32, children:List<u32>, token:components.Token, signature:Signature, start:u32, end:u32, option:u32, }
record Graph { nodes:List<Node>, root:u32, start:u32, end:u32, context:types.Context, }
record Encoding { nodes:List<Node>, valid:Bool, }
record Config { basis:u32, tokens:u32, nodes:u32, depth:u32, arguments:u32, steps:u32, }
record Capture { ok:Bool, failure:u32, normalized:List<u32>, graph:Graph, tokens:List<components.Token>, source_indices:List<u32>, spans:List<parser.Span>, family:u32, }
enum Failure { InvalidInput, Budget, }
fn default_config()->Config {return Config{basis:0,tokens:65535,nodes:65535,depth:4096,arguments:4096,steps:1000000};}
fn context(basis:u32)->types.Context {return types.Context{percentages:basis>0,basis:basis};}
fn limits(config:Config)->math.Limits {return math.Limits{tokens:config.tokens,nodes:config.nodes,depth:config.depth,arguments:config.arguments,steps:config.steps};}
fn magnitude(value:Int)->Option<u32> {
    let positive=if value<0 {0-value} else {value};
    if positive>65535 {return None;}
    if positive==0 {return Some(0);}
    if positive==1 {return Some(1);}
    let zero:u32=0;
    return Some(foldl(components.range(16),zero,fn(index)=>fn(result)=>if Int(result+wrapping_shl(1,15-index))<=positive {result+wrapping_shl(1,15-index)} else {result}));
}
fn power_step(state:Powers,value:Int)->Powers {return magnitude(value).fold(fn(size)=>Powers{values:state.values.concat([Power{negative:value<0,magnitude:size}]),valid:state.valid},fn(unit)=>Powers{..state,valid:false});}
fn signature(value:types.Signature)->Option<Signature> {
    if !types.valid(value) {return None;}
    let converted=foldl(value.powers,Powers{values:[],valid:true},fn(value)=>fn(state)=>power_step(state,value));
    return if converted.valid {Some(Signature{powers:converted.values,hint:value.hint})} else {None};
}
fn encoded(state:Encoding,node:math.Node)->Encoding {return signature(node.signature).fold(fn(value)=>Encoding{nodes:state.nodes.concat([Node{kind:node.kind,children:node.children,token:node.token,signature:value,start:node.start,end:node.end,option:node.option}]),valid:state.valid},fn(unit)=>Encoding{..state,valid:false});}
fn describe(value:math.Calculation)->Result<Graph,Failure> {
    if length(value.nodes)==0 || length(value.nodes)>65535 || value.root>=length(value.nodes) || !types.valid_context(value.context) {return Err(Failure.InvalidInput);}
    let result=foldl(value.nodes,Encoding{nodes:[],valid:true},fn(node)=>fn(state)=>encoded(state,node));
    return if result.valid {Ok(Graph{nodes:result.nodes,root:value.root,start:value.start,end:value.end,context:value.context})} else {Err(Failure.Budget)};
}
fn empty_graph()->Graph {return Graph{nodes:[],root:0,start:0,end:0,context:types.plain_context()};}
fn failed(code:u32)->Capture {return Capture{ok:false,failure:code,normalized:[],graph:empty_graph(),tokens:[],source_indices:[],spans:[],family:0};}
fn math_code(error:math.Failure)->u32 {return match error {math.Failure.InvalidInput=>1,math.Failure.Syntax=>2,math.Failure.Type=>3,math.Failure.Budget=>4,math.Failure.Unsupported=>5};}
fn family(value:types.Signature,context:types.Context)->u32 {return foldl(components.range(8),8,fn(index)=>fn(found)=>if found<8 {found} else {if types.matches(index,value,context) {index} else {found}});}
fn captured(values:parser.Values,input:grammar.Input,calculation:math.Calculation)->Capture {
    let kind=family(calculation.nodes.at_or(calculation.root,math.empty_node()).signature,calculation.context);
    if calculation.end!=length(input.tokens) {return failed(2);}
    if kind>7 {return failed(3);}
    return describe(calculation).fold(fn(graph)=>Capture{ok:true,failure:0,normalized:values.source.normalized,graph:graph,tokens:input.tokens,source_indices:input.source,spans:values.source.spans,family:kind},fn(error)=>failed(if error==Failure.Budget {4} else {1}));
}
fn parsed_input(values:parser.Values,input:grammar.Input,config:Config)->Capture {return math.parse(input,0,context(config.basis),limits(config)).fold(fn(calculation)=>captured(values,input,calculation),fn(error)=>failed(math_code(error)));}
fn parsed(values:parser.Values,config:Config)->Capture {return grammar.input(values,grammar.default_limits()).fold(fn(input)=>parsed_input(values,input,config),fn(error)=>failed(if error==grammar.Failure.Budget {4} else {1}));}
fn css_math_capture(input:List<u32>,config:Config)->Capture {
    if config.basis>7 || !math.valid_limits(limits(config)) || !components.units(input) {return failed(1);}
    if length(input)>8000000 {return failed(4);}
    return parser.parse(input,lexer.current_profile(),parser.default_limits()).fold(fn(values)=>parsed(values,config),fn(error)=>failed(if error==parser.Failure.Budget {4} else {1}));
}
