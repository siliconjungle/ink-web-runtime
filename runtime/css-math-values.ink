module Ink.Web.CSSMathValues;
import "css-math-parser.ink" as math;
import "css-math-types.ink" as types;
import "css-value-grammar.ink" as grammar;
import "css-numeric-range.ink" as numeric;
import "css-components.ink" as components;
import "text.ink" as text;
record Target { known:Bool, family:u32, mixed:Bool, integer:Bool, }
record Resolution { ends:List<u32>, unsupported:Bool, calculation:Option<math.Calculation>, range:List<u32>, integer:Bool, spent:u32, }
record Obligation { node:u32, start:u32, end:u32, calculation:math.Calculation, range:List<u32>, integer:Bool, }
record Pending { request:grammar.Request, node:grammar.Node, target:Target, machine:math.Machine, }
record Prepared { pending:Option<Pending>, value:Resolution, }
fn names()->List<List<u32>> {return [text.code_units("number"),text.code_units("length"),text.code_units("angle"),text.code_units("time"),text.code_units("frequency"),text.code_units("resolution"),text.code_units("flex")];}
fn target(name:List<u32>)->Target {
    let values=names();let empty=Target{known:false,family:0,mixed:false,integer:false};
    if name==text.code_units("integer") {return Target{known:true,family:0,mixed:false,integer:true};}
    if name==text.code_units("percentage") {return Target{known:true,family:7,mixed:false,integer:false};}
    return foldl(components.range(length(values)),empty,fn(index)=>fn(found)=>if values.at_or(index,[])==name {Target{known:true,family:index,mixed:false,integer:false}} else {if values.at_or(index,[]).concat(text.code_units("-percentage"))==name {Target{known:true,family:index,mixed:true,integer:false}} else {found}});
}
fn is_math(input:grammar.Input,cursor:u32,node:grammar.Node)->Bool {return target(node.name).known && input.tokens.at_or(cursor,components.empty_token()).kind==2;}
fn default_context(value:Target)->types.Context {return if value.mixed {types.Context{percentages:true,basis:if value.family==0 {7} else {value.family}}} else {if value.family==7 {types.percent_context()} else {types.plain_context()}};}
fn empty(spent:u32,unsupported:Bool)->Resolution {return Resolution{ends:[],unsupported:unsupported,calculation:None,range:[],integer:false,spent:spent};}
fn contains_percentage(input:grammar.Input,cursor:u32)->Bool {let end=input.after.at_or(cursor,cursor);return foldl(input.tokens.drop(cursor).take(end-cursor),false,fn(token)=>fn(found)=>found || token.kind==11);}
fn numeric_error(error:numeric.Failure)->grammar.Failure {return if error==numeric.Failure.Budget {grammar.Failure.Budget} else {if error==numeric.Failure.Context || error==numeric.Failure.Unsupported {grammar.Failure.Unsupported} else {grammar.Failure.InvalidGrammar}};}
fn ordered(lower:numeric.Bound,upper:numeric.Bound)->Result<Bool,grammar.Failure> {
    if lower.infinite || upper.infinite {return Ok(true);}
    return numeric.compare_scalar(lower.scalar,upper.scalar).fold(fn(order)=>if order.value==2 {Err(grammar.Failure.InvalidGrammar)} else {Ok(true)},fn(error)=>if error==numeric.Failure.Context || error==numeric.Failure.Unsupported {Ok(true)} else {Err(numeric_error(error))});
}
fn valid_range(name:List<u32>,range:List<u32>)->Result<Bool,grammar.Failure> {
    if length(range)==0 {return Ok(true);}
    return match numeric.parse(range,numeric.default_limits()) {Ok(value)=>match numeric.normalize_bound(name,value.lower) {Ok(lower)=>match numeric.normalize_bound(name,value.upper) {Ok(upper)=>ordered(lower,upper),Err(error)=>Err(numeric_error(error))},Err(error)=>Err(numeric_error(error))},Err(error)=>Err(numeric_error(error))};
}
fn accepted(input:grammar.Input,request:grammar.Request,node:grammar.Node,value:Target,calculation:math.Calculation,spent:u32)->Result<Resolution,grammar.Failure> {
    let signature=calculation.nodes.at_or(calculation.root,math.empty_node()).signature;
    if !(types.matches(value.family,signature,calculation.context) || value.mixed && types.matches(7,signature,calculation.context)) {return Ok(empty(spent,false));}
    return Ok(Resolution{ends:[calculation.end],unsupported:false,calculation:Some(calculation),range:node.range,integer:value.integer,spent:spent});
}
fn finished(input:grammar.Input,request:grammar.Request,node:grammar.Node,value:Target,state:math.Machine,budget:u32)->Result<Resolution,grammar.Failure> {
    let spent=budget-state.remaining;
    return match math.output(state) {Ok(calculation)=>accepted(input,request,node,value,calculation,spent),Err(error)=>if error==math.Failure.Budget {Err(grammar.Failure.Budget)} else {if error==math.Failure.InvalidInput {Err(grammar.Failure.InvalidInput)} else {Ok(empty(spent,error==math.Failure.Unsupported))}}};
}
fn resolve(input:grammar.Input,request:grammar.Request,node:grammar.Node,context:types.Context,explicit:Bool,remaining:u32)->Result<Resolution,grammar.Failure> {
    let value=target(node.name);
    if !value.known || !types.valid_context(context) {return Err(grammar.Failure.InvalidInput);}
    if remaining<=1 {return Err(grammar.Failure.Budget);}
    let range=valid_range(node.name,node.range);
    if range!=Ok(true) {return match range {Ok(valid)=>Err(grammar.Failure.InvalidGrammar),Err(error)=>if error==grammar.Failure.Unsupported {Ok(empty(1,true))} else {Err(error)}};}
    // A plain numeric leaf alone does not declare the host's percentage basis.
    // Keep unknown-context cases undecided instead of rejecting valid host math.
    let scan=if !explicit && !value.mixed && value.family!=7 {input.after.at_or(request.cursor,request.cursor)-request.cursor} else {0};
    if scan>=remaining-1 {return Err(grammar.Failure.Budget);}
    if scan>0 && contains_percentage(input,request.cursor) {return Ok(empty(scan,true));}
    let defaults=math.default_limits();let available=remaining-scan-1;let budget=if available<defaults.steps {available} else {defaults.steps};
    return finished(input,request,node,value,math.run(math.begin(input,request.cursor,if explicit {context} else {default_context(value)},math.Limits{..defaults,steps:budget})),budget).fold(fn(result)=>Ok(Resolution{..result,spent:result.spent+scan}),fn(error)=>Err(error));
}
// The integrated matcher advances this submachine one step at a time instead
// of nesting math.run inside its own grammar loop. Startup and every parser
// step consume the parent's budget; one final step is reserved for resolution.
fn prepare(input:grammar.Input,request:grammar.Request,node:grammar.Node,context:types.Context,explicit:Bool,remaining:u32)->Result<Prepared,grammar.Failure> {
    let value=target(node.name);
    if !value.known || !types.valid_context(context) {return Err(grammar.Failure.InvalidInput);}
    if remaining<=2 {return Err(grammar.Failure.Budget);}
    let range=valid_range(node.name,node.range);
    if range!=Ok(true) {return match range {Ok(valid)=>Err(grammar.Failure.InvalidGrammar),Err(error)=>if error==grammar.Failure.Unsupported {Ok(Prepared{pending:None,value:empty(1,true)})} else {Err(error)}};}
    let scan=if !explicit && !value.mixed && value.family!=7 {input.after.at_or(request.cursor,request.cursor)-request.cursor} else {0};
    if scan>=remaining-2 {return Err(grammar.Failure.Budget);}
    if scan>0 && contains_percentage(input,request.cursor) {return Ok(Prepared{pending:None,value:empty(scan+1,true)});}
    let defaults=math.default_limits();let available=remaining-scan-2;let budget=if available<defaults.steps {available} else {defaults.steps};
    return Ok(Prepared{pending:Some(Pending{request:request,node:node,target:value,machine:math.begin(input,request.cursor,if explicit {context} else {default_context(value)},math.Limits{..defaults,steps:budget})}),value:empty(scan+1,false)});
}
fn complete(pending:Pending)->Result<Resolution,grammar.Failure> {return finished(pending.machine.input,pending.request,pending.node,pending.target,pending.machine,pending.machine.remaining);}
