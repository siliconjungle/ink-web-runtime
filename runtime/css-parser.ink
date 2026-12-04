module Ink.Web.CSSParser;
import "css-lexer.ink" as lexer;
import "css-components.ink" as components;

// Flat component-value arena. All offsets are UTF-16 offsets into normalized
// source, never offsets into the original (possibly CRLF-containing) input.
// Comments remain in source gaps. EOF closes components without inventing tokens.
record Span { start:u32, end:u32, }
record Source { original:List<u32>, normalized:List<u32>, tokens:List<components.Token>, spans:List<Span>, lexical_errors:u32, }
record Values { source:Source, after:List<u32>, mates:List<u32>, unclosed:u32, }
record Limits { lexical:lexer.Limits, depth:u32, steps:u32, }
enum Failure { InvalidInput, Budget, InvalidState, Syntax, }
record Reading { lexer:lexer.Machine, spans:List<Span>, }
record Building { after:List<u32>, mates:List<u32>, stack:List<u32>, exceeded:Bool, }
record Walking { cursor:u32, roots:List<u32>, }
// This is a syntactic candidate, not a property-grammar or context admission.
// raw_start/end retain the entire post-colon source, including comments,
// whitespace and an optional !important. value contains trimmed arena roots.
record Declaration { name:List<u32>, important:Bool, value:List<u32>, start:u32, end:u32, raw_start:u32, raw_end:u32, value_valid:Bool, }
record DeclarationList { values:Values, declarations:List<Declaration>, discarded:u32, }
record Declarations { cursor:u32, declarations:List<Declaration>, discarded:u32, }

fn missing()->u32 {return 4294967295;}
fn default_limits()->Limits {return Limits{lexical:lexer.default_limits(),depth:4096,steps:1000000};}
fn lexical_failure(error:lexer.Failure)->Failure {return match error {lexer.Failure.InvalidInput=>Failure.InvalidInput,lexer.Failure.InvalidState=>Failure.InvalidState,lexer.Failure.Budget=>Failure.Budget};}
fn read_step(state:Reading)->Reading {
    let next=lexer.step(state.lexer);
    return Reading{lexer:next,spans:if length(next.output.tokens)>length(state.lexer.output.tokens) {state.spans.concat([Span{start:state.lexer.cursor,end:next.cursor}])} else {state.spans}};
}
fn scanned(original:List<u32>,state:Reading)->Result<Source,Failure> {
    return lexer.output(state.lexer).fold(fn(output)=>Ok(Source{original:original,normalized:state.lexer.input,tokens:output.tokens,spans:state.spans,lexical_errors:output.errors}),fn(error)=>Err(lexical_failure(error)));
}
fn scan(input:List<u32>,profile:lexer.Profile,limits:lexer.Limits)->Result<Source,Failure> {
    return lexer.begin(input,profile,limits).fold(fn(state)=>scanned(input,repeat_until(length(input)+1,Reading{lexer:state,spans:[]},fn(reading)=>lexer.done(reading.lexer),fn(index)=>fn(reading)=>read_step(reading))),fn(error)=>Err(lexical_failure(error)));
}
fn token(values:Values,index:u32)->components.Token {return values.source.tokens.at_or(index,components.empty_token());}
fn build_step(tokens:List<components.Token>,depth:u32,index:u32,state:Building)->Building {
    let item=tokens.at_or(index,components.empty_token());
    if components.closing(item.kind)>0 {
        return Building{..state,stack:state.stack.concat([index]),exceeded:state.exceeded || length(state.stack)>=depth};
    }
    let open=state.stack.at_or(length(state.stack)-if length(state.stack)>0 {1} else {0},missing());
    if length(state.stack)>0 && item.kind==components.closing(tokens.at_or(open,components.empty_token()).kind) {
        return Building{..state,stack:state.stack.take(length(state.stack)-1),after:buffer(state.after).set(open,index+1).freeze(),mates:buffer(state.mates).set(open,index).set(index,open).freeze()};
    }
    return state;
}
fn finish_open(end:u32,index:u32,state:Building)->Building {return Building{..state,after:buffer(state.after).set(index,end).freeze()};}
fn build(source:Source,limits:Limits)->Result<Values,Failure> {
    let count=length(source.tokens);
    if word_widen_u32_to_u64(count)*8>word_widen_u32_to_u64(limits.steps) {return Err(Failure.Budget);}
    let indices=components.range(count);
    let state=foldl(indices,Building{after:indices.map(fn(index)=>index+1),mates:indices.map(fn(index)=>missing()),stack:[],exceeded:false},fn(index)=>fn(state)=>build_step(source.tokens,limits.depth,index,state));
    if state.exceeded {return Err(Failure.Budget);}
    let completed=foldl(state.stack,state,fn(index)=>fn(state)=>finish_open(count,index,state));
    return Ok(Values{source:source,after:completed.after,mates:completed.mates,unclosed:length(state.stack)});
}
fn parse(input:List<u32>,profile:lexer.Profile,limits:Limits)->Result<Values,Failure> {
    if limits.depth==0 || limits.depth>65535 || limits.steps==0 {return Err(Failure.InvalidInput);}
    return scan(input,profile,limits.lexical).fold(fn(source)=>build(source,limits),fn(error)=>Err(error));
}
fn walk(values:Values,state:Walking)->Walking {return Walking{cursor:values.after.at_or(state.cursor,state.cursor+1),roots:state.roots.concat([state.cursor])};}
fn roots(values:Values,start:u32,end:u32)->List<u32> {
    return repeat_until(length(values.source.tokens)+1,Walking{cursor:start,roots:[]},fn(state)=>state.cursor>=end,fn(index)=>fn(state)=>walk(values,state)).roots;
}
fn whitespace(values:Values,index:u32)->Bool {return token(values,index).kind==13;}
fn skip_whitespace(values:Values,start:u32,end:u32)->u32 {return repeat_until(end-start,start,fn(index)=>!whitespace(values,index),fn(index)=>fn(cursor)=>cursor+1);}
fn trim_roots(values:Values,items:List<u32>)->List<u32> {
    let zero:u32=0;
    let first=repeat_until(length(items),zero,fn(index)=>!whitespace(values,items.at_or(index,missing())),fn(index)=>fn(count)=>count+1);
    let rest=items.drop(first);
    let last=repeat_until(length(rest),zero,fn(index)=>!whitespace(values,rest.at_or(length(rest)-index-1,missing())),fn(index)=>fn(count)=>count+1);
    return rest.take(length(rest)-last);
}
fn single(values:Values)->Result<u32,Failure> {
    let items=trim_roots(values,roots(values,0,length(values.source.tokens)));
    return if length(items)==1 {Ok(items.at_or(0,missing()))} else {Err(Failure.Syntax)};
}
fn non_whitespace(values:Values,items:List<u32>)->List<u32> {return foldl(items,[],fn(index)=>fn(result)=>if whitespace(values,index) {result} else {result.concat([index])});}
fn bang(values:Values,index:u32)->Bool {let item=token(values,index);return item.kind==9 && item.value==[33];}
fn important(values:Values,items:List<u32>)->Bool {
    let plain=non_whitespace(values,items);let size=length(plain);
    let word=token(values,plain.at_or(size-if size>0 {1} else {0},missing()));
    return size>=2 && bang(values,plain.at_or(size-2,missing())) && word.kind==1 && components.lower(word.value)==[105,109,112,111,114,116,97,110,116];
}
fn value_token_valid(values:Values,index:u32)->Bool {
    let item=token(values,index);
    return item.kind!=6 && item.kind!=8 && (!components.is_close(item.kind) || values.mates.at_or(index,missing())!=missing());
}
fn generic_value_valid(values:Values,items:List<u32>,custom:Bool)->Bool {
    let plain=non_whitespace(values,items);
    let braces=foldl(plain,false,fn(index)=>fn(found)=>found || token(values,index).kind==23);
    let top=foldl(items,true,fn(index)=>fn(valid)=>valid && !bang(values,index));
    let all=foldl(items,true,fn(index)=>fn(valid)=>valid && foldl(components.range(values.after.at_or(index,index+1)-index),true,fn(offset)=>fn(ok)=>ok && value_token_valid(values,index+offset)));
    return top && all && (custom || !braces || length(plain)==1);
}
fn candidate(values:Values,start:u32,end:u32)->Option<Declaration> {
    let name=token(values,start);let colon=skip_whitespace(values,start+1,end);
    if name.kind!=1 || colon>=end || token(values,colon).kind!=16 {return None;}
    let items=trim_roots(values,roots(values,colon+1,end));
    let marked=important(values,items);let plain=non_whitespace(values,items);
    let stop=if marked {plain.at_or(length(plain)-2,end)} else {end};
    let value=trim_roots(values,roots(values,colon+1,stop));
    let custom=components.custom_name(name.value);
    return Some(Declaration{name:if custom {name.value} else {components.lower(name.value)},important:marked,value:value,start:start,end:end,raw_start:values.source.spans.at_or(colon,Span{start:0,end:0}).end,raw_end:values.source.spans.at_or(end,Span{start:length(values.source.normalized),end:length(values.source.normalized)}).start,value_valid:generic_value_valid(values,value,custom)});
}
fn end_declaration(values:Values,start:u32,nested:Bool)->u32 {
    let count=length(values.source.tokens);
    return repeat_until(count+1,start,fn(cursor)=>cursor>=count || token(values,cursor).kind==17 || nested && token(values,cursor).kind==24,fn(index)=>fn(cursor)=>values.after.at_or(cursor,cursor+1));
}
fn at_rule_end(values:Values,start:u32)->u32 {
    let count=length(values.source.tokens);
    let end=repeat_until(count+1,start+1,fn(cursor)=>cursor>=count || token(values,cursor).kind==17 || token(values,cursor).kind==23,fn(index)=>fn(cursor)=>values.after.at_or(cursor,cursor+1));
    return if end>=count {count} else {values.after.at_or(end,end+1)};
}
fn append_declaration(state:Declarations,next:u32,item:Declaration)->Declarations {return Declarations{cursor:next,declarations:state.declarations.concat([item]),discarded:state.discarded};}
fn declaration_step(values:Values,state:Declarations)->Declarations {
    let count=length(values.source.tokens);let start=skip_whitespace(values,state.cursor,count);
    if start>=count {return Declarations{..state,cursor:count};}
    if token(values,start).kind==17 {return Declarations{..state,cursor:start+1};}
    if token(values,start).kind==3 {return Declarations{..state,cursor:at_rule_end(values,start),discarded:state.discarded+1};}
    let end=end_declaration(values,start,false);let next=if end<count {end+1} else {count};
    return candidate(values,start,end).fold(fn(item)=>append_declaration(state,next,item),fn(unit)=>Declarations{..state,cursor:next,discarded:state.discarded+1});
}
fn declarations(values:Values)->DeclarationList {
    let count=length(values.source.tokens);
    let state=repeat_until(count+1,Declarations{cursor:0,declarations:[],discarded:0},fn(state)=>state.cursor>=count,fn(index)=>fn(state)=>declaration_step(values,state));
    return DeclarationList{values:values,declarations:state.declarations,discarded:state.discarded};
}
fn parse_declarations(input:List<u32>,profile:lexer.Profile,limits:Limits)->Result<DeclarationList,Failure> {return parse(input,profile,limits).fold(fn(values)=>Ok(declarations(values)),fn(error)=>Err(error));}
