module Ink.Web.CSSLexer;
import "css-codepoints.ink" as chars;
import "css-components.ink" as components;

// Ordinary default CSS tokenization (unicode-ranges-allowed=false). The
// descriptor-specific unicode-range entry point belongs to the parser layer.
record Profile { legacy_non_ascii:Bool, }
record Limits { input:u32, tokens:u32, work:u64, }
enum Failure { InvalidInput, InvalidState, Budget, }
record Output { tokens:List<components.Token>, errors:u32, }
record Machine { schema:u32, input:List<u32>, cursor:u32, output:Output, profile:Profile, limits:Limits, work:u64, failure:Option<Failure>, }
record Escape { cursor:u32, value:List<u32>, errors:u32, }
record Hex { cursor:u32, value:u32, }
record Name { cursor:u32, value:List<u32>, errors:u32, done:Bool, }
record Number { cursor:u32, flags:u32, }
record Reading { cursor:u32, value:List<u32>, kind:u32, errors:u32, done:Bool, }
record Next { cursor:u32, token:components.Token, errors:u32, skip:Bool, }

fn current_profile()->Profile {return Profile{legacy_non_ascii:false};}
fn legacy_profile()->Profile {return Profile{legacy_non_ascii:true};}
fn default_limits()->Limits {return Limits{input:1048576,tokens:65535,work:100000000};}
fn at(input:List<u32>,cursor:u32)->u32 {return input.at_or(cursor,chars.eof());}
fn slice(input:List<u32>,start:u32,end:u32)->List<u32> {return input.drop(start).take(end-start);}
fn starts_ident(input:List<u32>,cursor:u32,profile:Profile)->Bool {
    let a=chars.point(input,cursor);let b=chars.point(input,cursor+a.width);let c=chars.point(input,cursor+a.width+b.width);
    return chars.identifier(a.value,b.value,c.value,profile.legacy_non_ascii);
}
fn hex_step(input:List<u32>,state:Hex)->Hex {return Hex{cursor:state.cursor+1,value:state.value*16+chars.hex(at(input,state.cursor))};}
fn escaped(input:List<u32>,slash:u32)->Escape {
    let start=slash+1;let value=at(input,start);
    if start>=length(input) {return Escape{cursor:length(input),value:[65533],errors:1};}
    if chars.hex(value)<16 {
        let hex=repeat_until(6,Hex{cursor:start,value:0},fn(state)=>chars.hex(at(input,state.cursor))>=16,fn(index)=>fn(state)=>hex_step(input,state));
        return Escape{cursor:hex.cursor+if chars.whitespace(at(input,hex.cursor)) {1} else {0},value:chars.encode(hex.value),errors:0};
    }
    let point=chars.point(input,start);
    return Escape{cursor:start+point.width,value:chars.encode(point.value),errors:0};
}
fn name_step(input:List<u32>,profile:Profile,state:Name)->Name {
    let point=chars.point(input,state.cursor);
    if chars.name(point.value,profile.legacy_non_ascii) {return Name{..state,cursor:state.cursor+point.width,value:state.value.concat(chars.encode(point.value))};}
    if chars.escape(point.value,at(input,state.cursor+1)) {
        let escaped=escaped(input,state.cursor);
        return Name{..state,cursor:escaped.cursor,value:state.value.concat(escaped.value),errors:state.errors+escaped.errors};
    }
    return Name{..state,done:true};
}
fn name(input:List<u32>,start:u32,profile:Profile)->Name {
    return repeat_until(length(input)-start+1,Name{cursor:start,value:[],errors:0,done:false},fn(state)=>state.done || state.cursor>=length(input),fn(index)=>fn(state)=>name_step(input,profile,state));
}
fn whitespace_end(input:List<u32>,start:u32)->u32 {
    return repeat_until(length(input)-start,start,fn(cursor)=>!chars.whitespace(at(input,cursor)),fn(index)=>fn(cursor)=>cursor+1);
}
fn digits_end(input:List<u32>,start:u32)->u32 {
    return repeat_until(length(input)-start,start,fn(cursor)=>!chars.digit(at(input,cursor)),fn(index)=>fn(cursor)=>cursor+1);
}
fn number(input:List<u32>,start:u32)->Number {
    let sign=if at(input,start)==43 || at(input,start)==45 {start+1} else {start};
    let whole=digits_end(input,sign);let fraction=at(input,whole)==46 && chars.digit(at(input,whole+1));
    let end=if fraction {digits_end(input,whole+1)} else {whole};let marker=at(input,end);
    let exponent_start=if at(input,end+1)==43 || at(input,end+1)==45 {end+2} else {end+1};
    let exponent=(marker==69 || marker==101) && chars.digit(at(input,exponent_start));
    return Number{cursor:if exponent {digits_end(input,exponent_start)} else {end},flags:if fraction || exponent {0} else {1}};
}
fn token(input:List<u32>,start:u32,end:u32,kind:u32,value:List<u32>,number:List<u32>,flags:u32)->components.Token {
    return components.Token{kind:kind,raw:slice(input,start,end),value:value,number:number,flags:flags};
}
fn plain(input:List<u32>,start:u32,end:u32,kind:u32)->Next {
    return Next{cursor:end,token:token(input,start,end,kind,slice(input,start,end),[],0),errors:0,skip:false};
}
fn with_errors(item:Next,errors:u32)->Next {return Next{cursor:item.cursor,token:item.token,errors:errors,skip:item.skip};}
fn numeric(input:List<u32>,start:u32,profile:Profile)->Next {
    let numeric=number(input,start);let raw=slice(input,start,numeric.cursor);
    if starts_ident(input,numeric.cursor,profile) {
        let unit=name(input,numeric.cursor,profile);
        return Next{cursor:unit.cursor,token:token(input,start,unit.cursor,12,unit.value,raw,numeric.flags),errors:unit.errors,skip:false};
    }
    let percent=at(input,numeric.cursor)==37;let end=numeric.cursor+if percent {1} else {0};
    return Next{cursor:end,token:token(input,start,end,if percent {11} else {10},raw,raw,if percent {0} else {numeric.flags}),errors:0,skip:false};
}
fn string_step(input:List<u32>,quote:u32,state:Reading)->Reading {
    let value=at(input,state.cursor);
    if value==chars.eof() {return Reading{..state,done:true,errors:state.errors+1};}
    if value==quote {return Reading{..state,cursor:state.cursor+1,done:true};}
    if value==10 {return Reading{..state,kind:6,done:true,errors:state.errors+1};}
    if value==92 {
        if state.cursor+1>=length(input) {return Reading{..state,cursor:length(input),done:true,errors:state.errors+1};}
        if at(input,state.cursor+1)==10 {return Reading{..state,cursor:state.cursor+2};}
        let escape=escaped(input,state.cursor);return Reading{..state,cursor:escape.cursor,value:state.value.concat(escape.value),errors:state.errors+escape.errors};
    }
    let point=chars.point(input,state.cursor);return Reading{..state,cursor:state.cursor+point.width,value:state.value.concat(chars.encode(point.value))};
}
fn quoted(input:List<u32>,start:u32)->Next {
    let result=repeat_until(length(input)-start+1,Reading{cursor:start+1,value:[],kind:5,errors:0,done:false},fn(state)=>state.done,fn(index)=>fn(state)=>string_step(input,at(input,start),state));
    return Next{cursor:result.cursor,token:token(input,start,result.cursor,result.kind,if result.kind==6 {slice(input,start,result.cursor)} else {result.value},[],0),errors:result.errors,skip:false};
}
fn bad_url_step(input:List<u32>,state:Reading)->Reading {
    let value=at(input,state.cursor);
    if value==41 || value==chars.eof() {return Reading{..state,cursor:state.cursor+if value==41 {1} else {0},done:true};}
    return Reading{..state,cursor:if chars.escape(value,at(input,state.cursor+1)) {escaped(input,state.cursor).cursor} else {state.cursor+chars.point(input,state.cursor).width}};
}
fn bad_url(input:List<u32>,state:Reading)->Reading {
    return repeat_until(length(input)-state.cursor+1,Reading{..state,kind:8,errors:state.errors+1},fn(state)=>state.done,fn(index)=>fn(state)=>bad_url_step(input,state));
}
fn url_step(input:List<u32>,state:Reading)->Reading {
    let value=at(input,state.cursor);
    if value==41 {return Reading{..state,cursor:state.cursor+1,done:true};}
    if value==chars.eof() {return Reading{..state,done:true,errors:state.errors+1};}
    if chars.whitespace(value) {
        let end=whitespace_end(input,state.cursor);let next=at(input,end);
        return if next==41 || next==chars.eof() {Reading{..state,cursor:end+if next==41 {1} else {0},done:true,errors:state.errors+if next==chars.eof() {1} else {0}}} else {bad_url(input,Reading{..state,cursor:end})};
    }
    if value==34 || value==39 || value==40 || chars.non_printable(value) {return bad_url(input,state);}
    if value==92 {
        if !chars.escape(value,at(input,state.cursor+1)) {return bad_url(input,state);}
        let escape=escaped(input,state.cursor);return Reading{..state,cursor:escape.cursor,value:state.value.concat(escape.value),errors:state.errors+escape.errors};
    }
    let point=chars.point(input,state.cursor);return Reading{..state,cursor:state.cursor+point.width,value:state.value.concat(chars.encode(point.value))};
}
fn url(input:List<u32>,start:u32,content:u32)->Next {
    let begin=whitespace_end(input,content);
    let result=repeat_until(length(input)-begin+1,Reading{cursor:begin,value:[],kind:7,errors:0,done:false},fn(state)=>state.done,fn(index)=>fn(state)=>url_step(input,state));
    return Next{cursor:result.cursor,token:token(input,start,result.cursor,result.kind,if result.kind==8 {slice(input,start,result.cursor)} else {result.value},[],0),errors:result.errors,skip:false};
}
fn ident(input:List<u32>,start:u32,profile:Profile)->Next {
    let name=name(input,start,profile);let paren=at(input,name.cursor)==40;
    if paren && components.lower(name.value)==[117,114,108] {
        let end=whitespace_end(input,name.cursor+1);let cursor=if end>name.cursor+1 {end-1} else {end};
        let next=at(input,end);
        if next==34 || next==39 {return Next{cursor:cursor,token:token(input,start,cursor,2,name.value,[],0),errors:name.errors,skip:false};}
        let result=url(input,start,name.cursor+1);return with_errors(result,result.errors+name.errors);
    }
    let end=name.cursor+if paren {1} else {0};return Next{cursor:end,token:token(input,start,end,if paren {2} else {1},name.value,[],0),errors:name.errors,skip:false};
}
fn comment(input:List<u32>,start:u32)->Next {
    let end=repeat_until(length(input)-start,start+2,fn(cursor)=>cursor>=length(input) || at(input,cursor)==42 && at(input,cursor+1)==47,fn(index)=>fn(cursor)=>cursor+1);
    return Next{cursor:if end<length(input) {end+2} else {length(input)},token:components.empty_token(),errors:if end>=length(input) {1} else {0},skip:true};
}
fn next(input:List<u32>,start:u32,profile:Profile)->Next {
    let a=at(input,start);let b=at(input,start+1);let c=at(input,start+2);
    if a==47 && b==42 {return comment(input,start);}
    if chars.whitespace(a) {return plain(input,start,whitespace_end(input,start),13);}
    if a==34 || a==39 {return quoted(input,start);}
    if a==35 && (chars.name(chars.point(input,start+1).value,profile.legacy_non_ascii) || chars.escape(b,c)) {
        let name=name(input,start+1,profile);return Next{cursor:name.cursor,token:token(input,start,name.cursor,4,name.value,[],if starts_ident(input,start+1,profile) {1} else {0}),errors:name.errors,skip:false};
    }
    if chars.number(a,b,c) {return numeric(input,start,profile);}
    if a==45 && b==45 && c==62 {return plain(input,start,start+3,15);}
    if a==60 && b==33 && c==45 && at(input,start+3)==45 {return plain(input,start,start+4,14);}
    if a==64 && starts_ident(input,start+1,profile) {
        let name=name(input,start+1,profile);return Next{cursor:name.cursor,token:token(input,start,name.cursor,3,name.value,[],0),errors:name.errors,skip:false};
    }
    if starts_ident(input,start,profile) {return ident(input,start,profile);}
    let kind:u32=if a==58 {16} else {if a==59 {17} else {if a==44 {18} else {if a==91 {19} else {if a==93 {20} else {if a==40 {21} else {if a==41 {22} else {if a==123 {23} else {if a==125 {24} else {9}}}}}}}}};
    return with_errors(plain(input,start,start+chars.point(input,start).width,kind),if a==92 {1} else {0});
}
fn begin(input:List<u32>,profile:Profile,limits:Limits)->Result<Machine,Failure> {
    if limits.input==0 || limits.input>8000000 || limits.tokens==0 || limits.tokens>65535 || !components.units(input) {return Err(Failure.InvalidInput);}
    if length(input)>limits.input || word_widen_u32_to_u64(length(input))*2>limits.work {return Err(Failure.Budget);}
    return Ok(Machine{schema:1,input:chars.preprocess(input),cursor:0,output:Output{tokens:[],errors:0},profile:profile,limits:limits,work:limits.work-word_widen_u32_to_u64(length(input))*2,failure:None});
}
fn done(state:Machine)->Bool {return state.failure!=None || state.cursor>=length(state.input);}
fn step(state:Machine)->Machine {
    if state.schema!=1 || state.cursor>length(state.input) {return Machine{..state,failure:Some(Failure.InvalidState)};}
    if done(state) {return state;}
    let item=next(state.input,state.cursor,state.profile);
    if item.cursor<=state.cursor || item.cursor>length(state.input) {return Machine{..state,failure:Some(Failure.InvalidState)};}
    let cost=word_widen_u32_to_u64(item.cursor-state.cursor)*8+word_widen_u32_to_u64(length(item.token.value))+16;
    if cost>state.work || !item.skip && length(state.output.tokens)>=state.limits.tokens {return Machine{..state,failure:Some(Failure.Budget)};}
    return Machine{..state,cursor:item.cursor,output:Output{tokens:if item.skip {state.output.tokens} else {state.output.tokens.concat([item.token])},errors:state.output.errors+item.errors},work:state.work-cost};
}
fn run_steps(state:Machine,steps:u32)->Machine {return repeat_until(steps,state,fn(state)=>done(state),fn(index)=>fn(state)=>step(state));}
fn run(state:Machine)->Machine {return run_steps(state,length(state.input)+1);}
fn output(state:Machine)->Result<Output,Failure> {return state.failure.fold(fn(error)=>Err(error),fn(unit)=>if !done(state) {Err(Failure.InvalidState)} else {Ok(state.output)});}
fn tokenize(input:List<u32>,profile:Profile,limits:Limits)->Result<Output,Failure> {return begin(input,profile,limits).fold(fn(state)=>output(run(state)),fn(error)=>Err(error));}
