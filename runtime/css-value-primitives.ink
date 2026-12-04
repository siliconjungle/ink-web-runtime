module Ink.Web.CSSValuePrimitives;
import "css-value-grammar.ink" as grammar;
import "css-components.ink" as components;
import "text.ink" as text;

// Ordinary leaf predicates. Typed math, numeric ranges and specialized types
// remain explicit unsupported requests, rather than approximate acceptance.
record Resolution { ends:List<u32>, unsupported:Bool, }
record Zero { valid:Bool, digit:Bool, exponent:Bool, }
fn zero_step(state:Zero,unit:u32)->Zero {
    if state.exponent {return state;}
    if unit==69 || unit==101 {return Zero{..state,exponent:true};}
    return Zero{..state,valid:state.valid && (unit==48 || unit==43 || unit==45 || unit==46),digit:state.digit || unit==48};
}
fn zero(value:List<u32>)->Bool {let state=foldl(value,Zero{valid:true,digit:false,exponent:false},fn(unit)=>fn(state)=>zero_step(state,unit));return state.valid && state.digit;}
fn word(value:List<u32>,choices:List<List<u32>>)->Bool {return foldl(choices,false,fn(choice)=>fn(found)=>found || value==choice);}
fn token_kind(name:List<u32>)->u32 {
    if name==text.code_units("ident-token") || name==text.code_units("ident") {return 1;}
    if name==text.code_units("function-token") {return 2;}
    if name==text.code_units("at-keyword-token") {return 3;}
    if name==text.code_units("hash-token") {return 4;}
    if name==text.code_units("string-token") || name==text.code_units("string") {return 5;}
    if name==text.code_units("url-token") {return 7;}
    if name==text.code_units("delim-token") {return 9;}
    if name==text.code_units("number-token") || name==text.code_units("number") {return 10;}
    if name==text.code_units("percentage-token") || name==text.code_units("percentage") {return 11;}
    if name==text.code_units("dimension-token") || name==text.code_units("dimension") {return 12;}
    if name==text.code_units("CDO-token") {return 14;}
    if name==text.code_units("CDC-token") {return 15;}
    if name==text.code_units("colon-token") {return 16;}
    if name==text.code_units("semicolon-token") {return 17;}
    if name==text.code_units("comma-token") {return 18;}
    if name==text.code_units("[-token") {return 19;}
    if name==text.code_units("]-token") {return 20;}
    if name==text.code_units("(-token") {return 21;}
    if name==text.code_units(")-token") {return 22;}
    if name==text.code_units("{-token") {return 23;}
    return if name==text.code_units("}-token") {24} else {0};
}
fn custom_ident(value:List<u32>)->Bool {return !word(components.lower(value),[text.code_units("initial"),text.code_units("inherit"),text.code_units("unset"),text.code_units("revert"),text.code_units("revert-layer"),text.code_units("default")]);}
fn length_unit(value:List<u32>)->Bool {
    return word(value,[text.code_units("px"),text.code_units("cm"),text.code_units("mm"),text.code_units("q"),text.code_units("in"),text.code_units("pt"),text.code_units("pc"),text.code_units("em"),text.code_units("ex"),text.code_units("cap"),text.code_units("ch"),text.code_units("ic"),text.code_units("lh"),text.code_units("rem"),text.code_units("rex"),text.code_units("rcap"),text.code_units("rch"),text.code_units("ric"),text.code_units("rlh")]) || viewport_unit(value);
}
fn viewport_unit(value:List<u32>)->Bool {
    let prefix=value.at_or(0,0);let rest=if prefix==115 || prefix==108 || prefix==100 {value.drop(1)} else {value};
    return word(rest,[text.code_units("vw"),text.code_units("vh"),text.code_units("vi"),text.code_units("vb"),text.code_units("vmin"),text.code_units("vmax")]) || word(value,[text.code_units("cqw"),text.code_units("cqh"),text.code_units("cqi"),text.code_units("cqb"),text.code_units("cqmin"),text.code_units("cqmax")]);
}
fn dimension_unit(name:List<u32>,unit:List<u32>)->Option<Bool> {
    if name==text.code_units("length") {return Some(length_unit(unit));}
    if name==text.code_units("angle") {return Some(word(unit,[text.code_units("deg"),text.code_units("grad"),text.code_units("rad"),text.code_units("turn")]));}
    if name==text.code_units("time") {return Some(word(unit,[text.code_units("s"),text.code_units("ms")]));}
    if name==text.code_units("frequency") {return Some(word(unit,[text.code_units("hz"),text.code_units("khz")]));}
    if name==text.code_units("resolution") {return Some(word(unit,[text.code_units("dpi"),text.code_units("dpcm"),text.code_units("dppx"),text.code_units("x")]));}
    if name==text.code_units("flex") {return Some(unit==text.code_units("fr"));}
    return None;
}
fn predicate(name:List<u32>,token:components.Token)->Option<Bool> {
    let kind=token_kind(name);
    // Scalar math functions require typed expression evaluation. Lexical token
    // predicates, by contrast, only classify the next token itself.
    if token.kind==2 && (name==text.code_units("number") || name==text.code_units("integer") || name==text.code_units("percentage") || dimension_unit(name,[])!=None) {return None;}
    if kind>0 {return Some(token.kind==kind);}
    if name==text.code_units("integer") {return Some(token.kind==10 && token.flags==1);}
    if name==text.code_units("zero") {return Some(token.kind==10 && zero(token.number));}
    if name==text.code_units("custom-ident") {return Some(token.kind==1 && custom_ident(token.value));}
    if name==text.code_units("dashed-ident") || name==text.code_units("custom-property-name") {return Some(token.kind==1 && components.custom_name(token.value));}
    return dimension_unit(name,components.lower(token.value)).fold(fn(valid)=>Some(token.kind==12 && valid || name==text.code_units("length") && token.kind==10 && zero(token.number)),fn(unit)=>None);
}
fn resolution(input:grammar.Input,request:grammar.Request,node:grammar.Node)->Resolution {
    if length(node.range)>0 {return Resolution{ends:[],unsupported:true};}
    return predicate(node.name,input.tokens.at_or(request.cursor,components.empty_token())).fold(fn(valid)=>Resolution{ends:if valid && request.cursor<length(input.tokens) {[request.cursor+1]} else {[]},unsupported:false},fn(unit)=>Resolution{ends:[],unsupported:true});
}
fn drive(state:grammar.Machine)->grammar.Machine {
    return state.pending.fold(fn(request)=>resolved(state,request,resolution(state.input,request,grammar.node(state.graph,request.node))),fn(unit)=>grammar.step(state));
}
fn resolved(state:grammar.Machine,request:grammar.Request,value:Resolution)->grammar.Machine {return grammar.resolve(state,value.ends,value.unsupported);}
fn run(state:grammar.Machine)->grammar.Machine {
    let end=repeat_until(state.remaining,state,fn(state)=>grammar.done(state),fn(index)=>fn(state)=>drive(state));
    return if grammar.done(end) {end} else {drive(end)};
}
