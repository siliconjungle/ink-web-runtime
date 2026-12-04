module Ink.Web.CSSValuePrimitives;
import "css-value-grammar.ink" as grammar;
import "css-components.ink" as components;
import "text.ink" as text;
import "css-numeric-units.ink" as units;
import "css-numeric-range.ink" as numeric;
import "css-math-values.ink" as math_values;
import "css-math-types.ink" as math_types;
import "css-math-parser.ink" as math_parser;

// Ordinary scalar predicates and typed calculation eligibility. Unknown context
// or specialized behavior stays Unsupported. Matching does not evaluate values.
record Resolution { ends:List<u32>, unsupported:Bool, }
record TypedState { machine:grammar.Machine, calculations:List<math_values.Obligation>, active:Option<math_values.Pending>, }
record TypedMatch { value:grammar.Match, calculations:List<math_values.Obligation>, }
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
fn first(state:grammar.Machine)->TypedState {return TypedState{machine:state,calculations:[],active:None};}
fn math_resolved(state:TypedState,request:grammar.Request,value:math_values.Resolution)->TypedState {
    let obligations=match value.calculation {Some(calculation)=>state.calculations.concat([math_values.Obligation{node:request.node,start:request.cursor,end:calculation.end,calculation:calculation,range:value.range,integer:value.integer}]),None=>state.calculations};
    if length(obligations)>state.machine.limits.captures {return TypedState{..state,machine:grammar.failed(state.machine,grammar.Failure.Budget),active:None};}
    return TypedState{machine:grammar.resolve(grammar.Machine{..state.machine,remaining:state.machine.remaining-value.spent},value.ends,value.unsupported),calculations:obligations,active:None};
}
fn prepared(state:TypedState,request:grammar.Request,value:math_values.Prepared)->TypedState {
    return match value.pending {Some(pending)=>TypedState{..state,machine:grammar.Machine{..state.machine,remaining:state.machine.remaining-value.value.spent},active:Some(pending)},None=>math_resolved(state,request,value.value)};
}
fn typed_requested(state:TypedState,request:grammar.Request,context:math_types.Context,explicit:Bool)->TypedState {
    let machine=state.machine;let node=grammar.node(machine.graph,request.node);
    return if math_values.is_math(machine.input,request.cursor,node) {match math_values.prepare(machine.input,request,node,context,explicit,machine.remaining) {Ok(value)=>prepared(state,request,value),Err(error)=>TypedState{..state,machine:grammar.failed(machine,error)}}} else {match checked_resolution(machine.input,request,node) {Ok(value)=>TypedState{..state,machine:grammar.resolve(machine,value.ends,value.unsupported)},Err(error)=>TypedState{..state,machine:grammar.failed(machine,error)}}};
}
fn advance_math(state:TypedState,pending:math_values.Pending)->TypedState {
    if math_parser.done(pending.machine) {return match math_values.complete(pending) {Ok(value)=>math_resolved(state,pending.request,value),Err(error)=>TypedState{..state,machine:grammar.failed(state.machine,error),active:None}};}
    if state.machine.remaining<=1 {return TypedState{..state,machine:grammar.failed(state.machine,grammar.Failure.Budget),active:None};}
    return TypedState{..state,machine:grammar.Machine{..state.machine,remaining:state.machine.remaining-1},active:Some(math_values.Pending{..pending,machine:math_parser.step(pending.machine)})};
}
fn typed_step(state:TypedState,context:math_types.Context,explicit:Bool)->TypedState {
    return match state.active {Some(pending)=>advance_math(state,pending),None=>match state.machine.pending {Some(request)=>typed_requested(state,request,context,explicit),None=>TypedState{..state,machine:grammar.step(state.machine)}}};
}
fn execute(state:grammar.Machine,context:math_types.Context,explicit:Bool)->TypedState {
    let initial=first(state);let end=repeat_until(state.remaining,initial,fn(state)=>grammar.done(state.machine),fn(index)=>fn(state)=>typed_step(state,context,explicit));
    return if grammar.done(end.machine) {end} else {typed_step(end,context,explicit)};
}
fn scalar_requested(state:grammar.Machine,request:grammar.Request)->grammar.Machine {return checked_resolution(state.input,request,grammar.node(state.graph,request.node)).fold(fn(value)=>grammar.resolve(state,value.ends,value.unsupported),fn(error)=>grammar.failed(state,error));}
fn scalar_drive(state:grammar.Machine)->grammar.Machine {return state.pending.fold(fn(request)=>scalar_requested(state,request),fn(unit)=>grammar.step(state));}
fn requested(state:grammar.Machine,request:grammar.Request)->grammar.Machine {
    let node=grammar.node(state.graph,request.node);
    if math_values.is_math(state.input,request.cursor,node) {return math_values.resolve(state.input,request,node,math_types.plain_context(),false,state.remaining).fold(fn(value)=>grammar.resolve(grammar.Machine{..state,remaining:state.remaining-value.spent},value.ends,value.unsupported),fn(error)=>grammar.failed(state,error));}
    return scalar_requested(state,request);
}
fn drive(state:grammar.Machine)->grammar.Machine {return state.pending.fold(fn(request)=>requested(state,request),fn(unit)=>grammar.step(state));}
fn resolved(state:grammar.Machine,request:grammar.Request,value:Resolution)->grammar.Machine {return grammar.resolve(state,value.ends,value.unsupported);}
fn has_math(input:grammar.Input)->Bool {return foldl(input.tokens,false,fn(token)=>fn(found)=>found || token.kind==2 && math_types.function_name(token.value)>0);}
fn run(state:grammar.Machine)->grammar.Machine {
    if has_math(state.input) {return execute(state,math_types.plain_context(),false).machine;}
    let end=repeat_until(state.remaining,state,fn(state)=>grammar.done(state),fn(index)=>fn(state)=>scalar_drive(state));
    return if grammar.done(end) {end} else {scalar_drive(end)};
}
fn run_context(state:grammar.Machine,context:math_types.Context)->grammar.Machine {return if math_types.valid_context(context) {execute(state,context,true).machine} else {grammar.failed(state,grammar.Failure.InvalidInput)};}
fn selected(obligation:math_values.Obligation,captures:List<grammar.Capture>)->Bool {return foldl(captures,false,fn(capture)=>fn(found)=>found || capture.node==obligation.node && capture.start==obligation.start && capture.end==obligation.end);}
fn duplicate(values:List<math_values.Obligation>,value:math_values.Obligation)->Bool {return foldl(values,false,fn(before)=>fn(found)=>found || before.node==value.node && before.start==value.start && before.end==value.end);}
fn select_step(values:List<math_values.Obligation>,value:math_values.Obligation,captures:List<grammar.Capture>)->List<math_values.Obligation> {return if selected(value,captures) && !duplicate(values,value) {values.concat([value])} else {values};}
fn typed_output(state:TypedState)->Result<TypedMatch,grammar.Failure> {return grammar.output(state.machine).fold(fn(value)=>Ok(TypedMatch{value:value,calculations:if value.matched {foldl(state.calculations,[],fn(item)=>fn(result)=>select_step(result,item,value.captures))} else {[]}}),fn(error)=>Err(error));}
fn match_context(graph:grammar.Graph,input:grammar.Input,context:math_types.Context,limits:grammar.Limits)->Result<TypedMatch,grammar.Failure> {
    if !math_types.valid_context(context) {return Err(grammar.Failure.InvalidInput);}
    return typed_output(execute(grammar.begin(graph,input,limits),context,true));
}
