module Ink.Web.CSSValuePrimitives;
import "css-value-grammar.ink" as grammar;
import "css-components.ink" as components;
import "text.ink" as text;
import "css-numeric-units.ink" as units;
import "css-numeric-range.ink" as numeric;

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
fn length_unit(value:List<u32>)->Bool {return units.length_unit(value);}
fn viewport_unit(value:List<u32>)->Bool {return units.viewport_unit(value);}
fn dimension_unit(name:List<u32>,unit:List<u32>)->Option<Bool> {return units.dimension_unit(name,unit);}
fn predicate(name:List<u32>,token:components.Token)->Option<Bool> {
    let kind=token_kind(name);
    // Scalar math functions require typed expression evaluation. Lexical token
    // predicates, by contrast, only classify the next token itself.
    if token.kind==2 && (name==text.code_units("number") || name==text.code_units("integer") || name==text.code_units("percentage") || dimension_unit(name,[])!=None) {return None;}
    if kind>0 {return Some(token.kind==kind);}
    if name==text.code_units("length-percentage") && token.kind==11 {return Some(true);}
    if name==text.code_units("integer") {return Some(token.kind==10 && token.flags==1);}
    if name==text.code_units("zero") {return Some(token.kind==10 && zero(token.number));}
    if name==text.code_units("custom-ident") {return Some(token.kind==1 && custom_ident(token.value));}
    if name==text.code_units("dashed-ident") || name==text.code_units("custom-property-name") {return Some(token.kind==1 && components.custom_name(token.value));}
    return dimension_unit(name,components.lower(token.value)).fold(fn(valid)=>Some((token.kind==12 && valid || (name==text.code_units("length") || name==text.code_units("length-percentage")) && token.kind==10 && zero(token.number)) && (name!=text.code_units("resolution") || token.number.at_or(0,0)!=45 || zero(token.number))),fn(unit)=>None);
}
fn numeric_error(error:numeric.Failure)->grammar.Failure {return match error {numeric.Failure.Budget=>grammar.Failure.Budget,numeric.Failure.InvalidInput=>grammar.Failure.InvalidGrammar,numeric.Failure.InvalidRange=>grammar.Failure.InvalidGrammar,numeric.Failure.Context=>grammar.Failure.Unsupported,numeric.Failure.Unsupported=>grammar.Failure.Unsupported};}
fn numeric_resolution(input:grammar.Input,request:grammar.Request,node:grammar.Node)->Result<Resolution,grammar.Failure> {
    let token=input.tokens.at_or(request.cursor,components.empty_token());
    return numeric.matches(node.name,token,node.range,numeric.default_limits()).fold(fn(outcome)=>Ok(Resolution{ends:if outcome.accepted {[request.cursor+1]} else {[]},unsupported:false}),fn(error)=>if error==numeric.Failure.Context || error==numeric.Failure.Unsupported {Ok(Resolution{ends:[],unsupported:true})} else {Err(numeric_error(error))});
}
fn eligible_resolution(input:grammar.Input,request:grammar.Request,node:grammar.Node,valid:Bool)->Result<Resolution,grammar.Failure> {
    if !valid || request.cursor>=length(input.tokens) {return Ok(Resolution{ends:[],unsupported:false});}
    return if length(node.range)>0 {numeric_resolution(input,request,node)} else {Ok(Resolution{ends:[request.cursor+1],unsupported:false})};
}
fn checked_resolution(input:grammar.Input,request:grammar.Request,node:grammar.Node)->Result<Resolution,grammar.Failure> {
    return predicate(node.name,input.tokens.at_or(request.cursor,components.empty_token())).fold(fn(valid)=>eligible_resolution(input,request,node,valid),fn(unit)=>Ok(Resolution{ends:[],unsupported:true}));
}
// Compatibility accessor cannot expose a budget error; the actual machine
// driver below uses the checked form and preserves Budget/InvalidGrammar.
fn resolution(input:grammar.Input,request:grammar.Request,node:grammar.Node)->Resolution {return checked_resolution(input,request,node).fold(fn(value)=>value,fn(error)=>Resolution{ends:[],unsupported:true});}
fn requested(state:grammar.Machine,request:grammar.Request)->grammar.Machine {return checked_resolution(state.input,request,grammar.node(state.graph,request.node)).fold(fn(value)=>grammar.resolve(state,value.ends,value.unsupported),fn(error)=>grammar.failed(state,error));}
fn drive(state:grammar.Machine)->grammar.Machine {return state.pending.fold(fn(request)=>requested(state,request),fn(unit)=>grammar.step(state));}
fn resolved(state:grammar.Machine,request:grammar.Request,value:Resolution)->grammar.Machine {return grammar.resolve(state,value.ends,value.unsupported);}
fn run(state:grammar.Machine)->grammar.Machine {
    let end=repeat_until(state.remaining,state,fn(state)=>grammar.done(state),fn(index)=>fn(state)=>drive(state));
    return if grammar.done(end) {end} else {drive(end)};
}
