module Ink.Web.CSSUnicodeRange;
import "css-codepoints.ink" as chars;
import "css-components.ink" as components;
import "css-lexer.ink" as lexer;

// The font descriptor reparses source with unicode ranges enabled. It does not
// reinterpret the default lexer token values or join tokens across comments.
record Range { first:u32, last:u32, }
record Span { start:u32, end:u32, }
record Descriptor { original:List<u32>, normalized:List<u32>, ranges:List<Range>, spans:List<Span>, }
record Limits { input:u32, ranges:u32, work:u64, }
enum Failure { InvalidInput, Syntax, Budget, }
record Digits { cursor:u32, value:u32, count:u32, }
record Wildcard { cursor:u32, first:u32, last:u32, count:u32, }
record Read { cursor:u32, value:Range, }
record Trivia { cursor:u32, done:Bool, }
record Machine { descriptor:Descriptor, cursor:u32, remaining:u64, limits:Limits, done:Bool, failure:Option<Failure>, }
record Writing { output:List<u32>, failure:Option<Failure>, }

fn default_limits()->Limits {return Limits{input:1048576,ranges:65535,work:100000000};}
fn at(input:List<u32>,index:u32)->u32 {return input.at_or(index,chars.eof());}
fn accepted_bounds(first:u32,last:u32)->Bool {return first<=last && last<=1114111;}
fn valid(value:Range)->Bool {return accepted_bounds(value.first,value.last);}
fn contains(value:Range,point:u32)->Bool {return valid(value) && point>=value.first && point<=value.last;}
fn contains_any(ranges:List<Range>,point:u32)->Bool {return foldl(ranges,false,fn(value)=>fn(found)=>found || contains(value,point));}
fn starts(input:List<u32>,cursor:u32)->Bool {let first=at(input,cursor);return (first==85 || first==117) && at(input,cursor+1)==43 && (chars.hex(at(input,cursor+2))<16 || at(input,cursor+2)==63);}
fn digit_step(input:List<u32>,state:Digits)->Digits {return Digits{cursor:state.cursor+1,value:state.value*16+chars.hex(at(input,state.cursor)),count:state.count+1};}
fn digits(input:List<u32>,start:u32)->Digits {return repeat_until(6,Digits{cursor:start,value:0,count:0},fn(state)=>chars.hex(at(input,state.cursor))>=16,fn(index)=>fn(state)=>digit_step(input,state));}
fn wildcard_step(state:Wildcard)->Wildcard {return Wildcard{cursor:state.cursor+1,first:state.first*16,last:state.last*16+15,count:state.count+1};}
fn consume(input:List<u32>,start:u32)->Read {
    let head=digits(input,start+2);
    let wildcard=repeat_until(6-head.count,Wildcard{cursor:head.cursor,first:head.value,last:head.value,count:0},fn(state)=>at(input,state.cursor)!=63,fn(index)=>fn(state)=>wildcard_step(state));
    if wildcard.count>0 {return Read{cursor:wildcard.cursor,value:Range{first:wildcard.first,last:wildcard.last}};}
    if at(input,head.cursor)==45 && chars.hex(at(input,head.cursor+1))<16 {
        let tail=digits(input,head.cursor+1);return Read{cursor:tail.cursor,value:Range{first:head.value,last:tail.value}};
    }
    return Read{cursor:head.cursor,value:Range{first:head.value,last:head.value}};
}
fn trivia_step(input:List<u32>,state:Trivia)->Trivia {
    if state.cursor>=length(input) {return Trivia{..state,done:true};}
    let a=at(input,state.cursor);let b=at(input,state.cursor+1);
    if chars.whitespace(a) {return Trivia{cursor:lexer.whitespace_end(input,state.cursor),done:false};}
    if a==47 && b==42 {return Trivia{cursor:lexer.comment(input,state.cursor).cursor,done:false};}
    return Trivia{..state,done:true};
}
fn skip(input:List<u32>,start:u32)->u32 {return repeat_until(length(input)+1,Trivia{cursor:start,done:false},fn(state)=>state.done,fn(index)=>fn(state)=>trivia_step(input,state)).cursor;}
fn begin(input:List<u32>,limits:Limits)->Result<Machine,Failure> {
    if limits.input==0 || limits.input>8000000 || limits.ranges==0 || limits.ranges>65535 || !components.units(input) {return Err(Failure.InvalidInput);}
    let cost=word_widen_u32_to_u64(length(input))*2;
    if length(input)>limits.input || cost>limits.work {return Err(Failure.Budget);}
    return Ok(Machine{descriptor:Descriptor{original:input,normalized:chars.preprocess(input),ranges:[],spans:[]},cursor:0,remaining:limits.work-cost,limits:limits,done:false,failure:None});
}
fn failed(state:Machine,error:Failure)->Machine {return Machine{..state,failure:Some(error),done:true};}
fn consumed(state:Machine,start:u32,item:Read)->Machine {
    let input=state.descriptor.normalized;let after=skip(input,item.cursor);let end=after>=length(input);
    let next=after+if end {0} else {1};let cost=word_widen_u32_to_u64(next-state.cursor)*8+32;
    if cost>state.remaining || length(state.descriptor.ranges)>=state.limits.ranges {return failed(state,Failure.Budget);}
    if !end && at(input,after)!=44 {return failed(state,Failure.Syntax);}
    return Machine{..state,cursor:next,remaining:state.remaining-cost,done:end,descriptor:Descriptor{..state.descriptor,ranges:state.descriptor.ranges.concat([item.value]),spans:state.descriptor.spans.concat([Span{start:start,end:item.cursor}])}};
}
fn step(state:Machine)->Machine {
    if state.done {return state;}
    let input=state.descriptor.normalized;let start=skip(input,state.cursor);
    if word_widen_u32_to_u64(start-state.cursor)*8+16>state.remaining {return failed(state,Failure.Budget);}
    if !starts(input,start) {return failed(state,Failure.Syntax);}
    let item=consume(input,start);
    if word_widen_u32_to_u64(item.cursor-state.cursor)*8+32>state.remaining {return failed(state,Failure.Budget);}
    return if valid(item.value) {consumed(state,start,item)} else {failed(state,Failure.Syntax)};
}
fn run_steps(state:Machine,count:u32)->Machine {return repeat_until(count,state,fn(state)=>state.done,fn(index)=>fn(state)=>step(state));}
fn run(state:Machine)->Machine {return run_steps(state,length(state.descriptor.normalized)+1);}
fn output(state:Machine)->Result<Descriptor,Failure> {return state.failure.fold(fn(error)=>Err(error),fn(unit)=>if state.done {Ok(state.descriptor)} else {Err(Failure.InvalidInput)});}
fn parse(input:List<u32>,limits:Limits)->Result<Descriptor,Failure> {return begin(input,limits).fold(fn(state)=>output(run(state)),fn(error)=>Err(error));}

fn hex_digit(value:u32)->u32 {return if value<10 {48+value} else {55+value};}
fn hex(value:u32)->List<u32> {
    let digits=repeat_until(6,Digits{cursor:value,value:0,count:0},fn(state)=>state.cursor==0 && state.count>0,fn(index)=>fn(state)=>Digits{cursor:quot_or(state.cursor,16,0),value:state.value,count:state.count+1});
    return repeat_until(digits.count,[],fn(result)=>false,fn(index)=>fn(result)=>result.concat([hex_digit(wrapping_shr(value,(digits.count-index-1)*4)&15)]));
}
fn spelling(value:Range)->List<u32> {let prefix:List<u32>=[85,43];let dash:List<u32>=[45];return prefix.concat(hex(value.first)).concat(if value.first==value.last {[]} else {dash.concat(hex(value.last))});}
fn write_range(ranges:List<Range>,max_output:u32,index:u32,state:Writing)->Writing {
    if state.failure!=None {return state;}
    let value=ranges.at_or(index,Range{first:1,last:0});
    if !valid(value) {return Writing{..state,failure:Some(Failure.InvalidInput)};}
    let comma:List<u32>=if index==0 {[]} else {[44,32]};let added=comma.concat(spelling(value));
    return if length(state.output)>max_output || length(added)>max_output-length(state.output) {Writing{..state,failure:Some(Failure.Budget)}} else {Writing{output:state.output.concat(added),failure:None}};
}
fn serialize(ranges:List<Range>,max_output:u32)->Result<List<u32>,Failure> {
    if length(ranges)==0 || max_output==0 || max_output>8000000 {return Err(Failure.InvalidInput);}
    if length(ranges)>65535 {return Err(Failure.Budget);}
    let state=foldl(components.range(length(ranges)),Writing{output:[],failure:None},fn(index)=>fn(state)=>write_range(ranges,max_output,index,state));
    return state.failure.fold(fn(error)=>Err(error),fn(unit)=>Ok(state.output));
}
