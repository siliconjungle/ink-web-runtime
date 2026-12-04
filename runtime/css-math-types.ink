module Ink.Web.CSSMathTypes;
import "css-components.ink" as components;
import "css-numeric-units.ink" as units;
import "text.ink" as text;

// Fixed canonical base ordering: length,angle,time,frequency,resolution,flex,
// percent. Exponents are mathematical integers; hint0 is null,1..7 are bases.
// This is type algebra, not calculation evaluation, rounding or range clamping.
record Signature { powers:List<Int>, hint:u32, }
record Context { percentages:Bool, basis:u32, }
record Pair { left:Signature, right:Signature, }
record Argument { signature:Signature, none:Bool, }
record Consistency { signature:Signature, present:Bool, valid:Bool, }
enum Failure { InvalidSignature, InvalidContext, Incompatible, InvalidFunction, UnsupportedFunction, }
fn plain_context()->Context {return Context{percentages:false,basis:0};}
fn length_context()->Context {return Context{percentages:true,basis:1};}
fn percent_context()->Context {return Context{percentages:true,basis:7};}
fn number()->Signature {return Signature{powers:[0,0,0,0,0,0,0],hint:0};}
fn base(index:u32)->Signature {return Signature{powers:components.range(7).map(fn(at)=>if at+1==index {Int(1)} else {Int(0)}),hint:0};}
fn valid(value:Signature)->Bool {return length(value.powers)==7 && value.hint<=7 && (value.hint==0 || value.hint==7 || value.powers.at_or(6,Int(0))==0);}
fn valid_context(context:Context)->Bool {return context.basis<=7 && (context.percentages || context.basis==0);}
fn compatible_hint(a:u32,b:u32)->Bool {return a==0 || b==0 || a==b;}
fn applied(value:Signature,hint:u32)->Signature {
    return Signature{powers:components.range(7).map(fn(index)=>if hint>0 && hint<7 {if index+1==hint {value.powers.at_or(index,Int(0))+value.powers.at_or(6,Int(0))} else {if index==6 {Int(0)} else {value.powers.at_or(index,Int(0))}}} else {value.powers.at_or(index,Int(0))}),hint:hint};
}
fn apply_hint(value:Signature,hint:u32)->Result<Signature,Failure> {return if !valid(value) || hint>7 {Err(Failure.InvalidSignature)} else {if value.hint!=0 && value.hint!=hint {Err(Failure.Incompatible)} else {Ok(applied(value,hint))}};}
fn aligned(left:Signature,right:Signature)->Result<Pair,Failure> {
    if !valid(left) || !valid(right) {return Err(Failure.InvalidSignature);}
    if !compatible_hint(left.hint,right.hint) {return Err(Failure.Incompatible);}
    let hint=if left.hint!=0 {left.hint} else {right.hint};
    return Ok(Pair{left:applied(left,hint),right:applied(right,hint)});
}
fn inferred(pair:Pair,hint:u32)->Option<Signature> {let left=applied(pair.left,hint);let right=applied(pair.right,hint);return if left.powers==right.powers {Some(left)} else {None};}
fn non_percent(value:Signature)->Bool {return foldl(value.powers.take(6),false,fn(power)=>fn(any)=>any || power!=0);}
fn add_aligned(pair:Pair)->Result<Signature,Failure> {
    if pair.left.powers==pair.right.powers {return Ok(pair.left);}
    let has_percent=pair.left.powers.at_or(6,Int(0))!=0 || pair.right.powers.at_or(6,Int(0))!=0;
    if !has_percent || !(non_percent(pair.left) || non_percent(pair.right)) || pair.left.hint!=0 {return Err(Failure.Incompatible);}
    let result:Option<Signature>=foldl(components.range(6),None,fn(index)=>fn(result)=>if result!=None {result} else {inferred(pair,index+1)});
    return result.fold(fn(value)=>Ok(value),fn(unit)=>Err(Failure.Incompatible));
}
fn add(left:Signature,right:Signature)->Result<Signature,Failure> {return aligned(left,right).fold(fn(pair)=>add_aligned(pair),fn(error)=>Err(error));}
fn multiply_aligned(pair:Pair)->Signature {return Signature{powers:components.range(7).map(fn(index)=>pair.left.powers.at_or(index,Int(0))+pair.right.powers.at_or(index,Int(0))),hint:pair.left.hint};}
fn multiply(left:Signature,right:Signature)->Result<Signature,Failure> {return aligned(left,right).fold(fn(pair)=>Ok(multiply_aligned(pair)),fn(error)=>Err(error));}
fn invert(value:Signature)->Result<Signature,Failure> {return if valid(value) {Ok(Signature{..value,powers:value.powers.map(fn(power)=>0-power)})} else {Err(Failure.InvalidSignature)};}
fn divide(left:Signature,right:Signature)->Result<Signature,Failure> {return invert(right).fold(fn(inverse)=>multiply(left,inverse),fn(error)=>Err(error));}
fn dimension(unit:List<u32>)->Option<u32> {
    if units.length_unit(unit) {return Some(1);}
    if units.dimension_unit(text.code_units("angle"),unit)==Some(true) {return Some(2);}
    if units.dimension_unit(text.code_units("time"),unit)==Some(true) {return Some(3);}
    if units.dimension_unit(text.code_units("frequency"),unit)==Some(true) {return Some(4);}
    if units.dimension_unit(text.code_units("resolution"),unit)==Some(true) {return Some(5);}
    return if unit==text.code_units("fr") {Some(6)} else {None};
}
fn percentage(context:Context)->Result<Signature,Failure> {return if valid_context(context) {Ok(applied(base(7),if context.percentages && context.basis>0 {context.basis} else {7}))} else {Err(Failure.InvalidContext)};}
fn terminal(token:components.Token,context:Context)->Result<Signature,Failure> {
    if !valid_context(context) {return Err(Failure.InvalidContext);}
    if token.kind==10 {return Ok(number());}
    if token.kind==11 {return percentage(context);}
    if token.kind==12 {return dimension(components.lower(token.value)).fold(fn(index)=>Ok(base(index)),fn(unit)=>Err(Failure.Incompatible));}
    return Err(Failure.Incompatible);
}
fn hint_matches(value:Signature,context:Context)->Bool {return value.hint==0 || context.percentages && value.hint==if context.basis>0 {context.basis} else {7};}
fn matches(index:u32,value:Signature,context:Context)->Bool {let powers=if index==0 {number().powers} else {base(index).powers};return valid(value) && valid_context(context) && index<=7 && value.powers==powers && (if index==7 {value.hint==0 || value.hint==7} else {hint_matches(value,context)});}
fn scalar(value:Signature,context:Context)->Bool {return foldl(components.range(8),false,fn(index)=>fn(found)=>found || matches(index,value,context));}
fn consistent_step(state:Consistency,item:Argument)->Consistency {
    if !state.valid || item.none {return state;}
    if !valid(item.signature) {return Consistency{..state,valid:false};}
    return if !state.present {Consistency{signature:item.signature,present:true,valid:true}} else {add(state.signature,item.signature).fold(fn(value)=>Consistency{signature:value,present:true,valid:true},fn(error)=>Consistency{..state,valid:false})};
}
fn consistent(arguments:List<Argument>)->Result<Signature,Failure> {let state=foldl(arguments,Consistency{signature:number(),present:false,valid:true},fn(item)=>fn(state)=>consistent_step(state,item));return if state.valid && state.present {Ok(state.signature)} else {Err(Failure.Incompatible)};}
fn argument(value:Signature)->Argument {return Argument{signature:value,none:false};}
// Codes1..21 correspond to calc,min,max,clamp,round,mod,rem,sin,cos,tan,
// asin,acos,atan,atan2,pow,sqrt,hypot,log,exp,abs,sign.
fn function_name(name:List<u32>)->u32 {
    let names=[text.code_units("calc"),text.code_units("min"),text.code_units("max"),text.code_units("clamp"),text.code_units("round"),text.code_units("mod"),text.code_units("rem"),text.code_units("sin"),text.code_units("cos"),text.code_units("tan"),text.code_units("asin"),text.code_units("acos"),text.code_units("atan"),text.code_units("atan2"),text.code_units("pow"),text.code_units("sqrt"),text.code_units("hypot"),text.code_units("log"),text.code_units("exp"),text.code_units("abs"),text.code_units("sign")];
    return foldl(components.range(length(names)),0,fn(index)=>fn(found)=>if names.at_or(index,[])==components.lower(name) {index+1} else {found});
}
fn arity(kind:u32,count:u32)->Bool {
    if kind==2 || kind==3 || kind==17 {return count>0;}
    if kind==4 {return count==3;}
    if kind==5 || kind==18 {return count==1 || count==2;}
    if kind==6 || kind==7 || kind==14 || kind==15 {return count==2;}
    return count==1;
}
fn none_valid(kind:u32,index:u32,item:Argument)->Bool {return !item.none || kind==4 && index!=1;}
fn changed_base(input:Signature,index:u32)->Signature {return Signature{powers:base(index).powers,hint:input.hint};}
fn function_consistent(kind:u32,signature:Signature,context:Context,strategy:u32,count:u32)->Result<Signature,Failure> {
    if kind==1 || kind==20 {return Ok(signature);}
    if kind==2 || kind==3 || kind==4 || kind==6 || kind==7 || kind==17 {return Ok(signature);}
    if kind==5 {return if strategy==4 {if matches(1,signature,context) {Ok(signature)} else {Err(Failure.Incompatible)}} else {if count==2 || matches(0,signature,context) {Ok(signature)} else {Err(Failure.Incompatible)}};}
    if kind==8 || kind==9 || kind==10 {return if matches(0,signature,context) || matches(2,signature,context) {Ok(changed_base(signature,0))} else {Err(Failure.Incompatible)};}
    if kind==11 || kind==12 || kind==13 {return if matches(0,signature,context) {Ok(changed_base(signature,2))} else {Err(Failure.Incompatible)};}
    if kind==14 {return if scalar(signature,context) {Ok(changed_base(signature,2))} else {Err(Failure.Incompatible)};}
    if kind==21 {return if scalar(signature,context) {Ok(changed_base(signature,0))} else {Err(Failure.Incompatible)};}
    return if matches(0,signature,context) {Ok(signature)} else {Err(Failure.Incompatible)};
}
fn function_type(kind:u32,arguments:List<Argument>,context:Context,strategy:u32)->Result<Signature,Failure> {
    if kind<1 || kind>21 {return Err(Failure.UnsupportedFunction);}
    if !valid_context(context) {return Err(Failure.InvalidContext);}
    if !foldl(arguments,true,fn(item)=>fn(ok)=>ok && valid(item.signature)) {return Err(Failure.InvalidSignature);}
    if !arity(kind,length(arguments)) || strategy>4 || kind!=5 && strategy!=0 || !foldl(components.range(length(arguments)),true,fn(index)=>fn(ok)=>ok && none_valid(kind,index,arguments.at_or(index,argument(number())))) {return Err(Failure.InvalidFunction);}
    return consistent(arguments).fold(fn(signature)=>function_consistent(kind,signature,context,strategy,length(arguments)),fn(error)=>Err(error));
}
