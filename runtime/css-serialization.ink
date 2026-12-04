module Ink.Web.CSSSerialization;
import "css-codepoints.ink" as chars;
import "css-components.ink" as components;
import "css-lexer.ink" as lexer;

// Token-stream output, followed by ordinary retokenization. Raw capture text
// does not authorize the computed token fields. Property-specific CSSOM
// formatting and numeric-value canonicalization are separate parser stages.
enum Failure { InvalidInput, Budget, Unrepresentable, }
record Hex { value:u32, text:List<u32>, }
record Encoding { cursor:u32, text:List<u32>, }
record Signature { kind:u32, value:List<u32>, number:List<u32>, flags:u32, }
record Writing { text:List<u32>, failed:Bool, }
fn one(value:u32)->List<u32> {return [value];}
fn hex_step(state:Hex)->Hex {
    let digit=rem_or(state.value,16,0);
    return Hex{value:quot_or(state.value,16,0),text:[if digit<10 {48+digit} else {87+digit}].concat(state.text)};
}
fn escaped(value:u32)->List<u32> {
    let result=repeat_until(6,Hex{value:value,text:[]},fn(state)=>state.value==0 && length(state.text)>0,fn(index)=>fn(state)=>hex_step(state));
    return one(92).concat(result.text).concat([32]);
}
fn identifier_step(value:List<u32>,unrestricted:Bool,force_first:Bool,profile:lexer.Profile,state:Encoding)->Encoding {
    let point=chars.point(value,state.cursor);let first=value.at_or(0,0);
    let escape=state.cursor==0 && force_first || !chars.name(point.value,profile.legacy_non_ascii) ||
        !unrestricted && (chars.digit(point.value) && (state.cursor==0 || state.cursor==1 && first==45) || length(value)==1 && first==45);
    return Encoding{cursor:state.cursor+point.width,text:state.text.concat(if escape {escaped(point.value)} else {chars.encode(point.value)})};
}
fn identifier(value:List<u32>,unrestricted:Bool,force_first:Bool,profile:lexer.Profile)->List<u32> {
    return repeat_until(length(value),Encoding{cursor:0,text:[]},fn(state)=>state.cursor>=length(value),fn(index)=>fn(state)=>identifier_step(value,unrestricted,force_first,profile,state)).text;
}
fn string_step(value:List<u32>,url:Bool,state:Encoding)->Encoding {
    let point=chars.point(value,state.cursor);
    let item=if url || chars.non_printable(point.value) || point.value==10 || point.value==13 || point.value==12 {escaped(point.value)} else {
        if point.value==34 || point.value==92 {[92,point.value]} else {chars.encode(point.value)}
    };
    return Encoding{cursor:state.cursor+point.width,text:state.text.concat(item)};
}
fn string(value:List<u32>,url:Bool)->List<u32> {
    return repeat_until(length(value),Encoding{cursor:0,text:[]},fn(state)=>state.cursor>=length(value),fn(index)=>fn(state)=>string_step(value,url,state)).text;
}
fn punctuation(kind:u32)->List<u32> {
    if kind==14 {return [60,33,45,45];}
    if kind==15 {return [45,45,62];}
    let codes:List<u32>=[58,59,44,91,93,40,41,123,125];
    return if kind>=16 && kind<=24 {[codes.at_or(kind-16,0)]} else {[]};
}
fn atom(token:components.Token,profile:lexer.Profile)->List<u32> {
    if token.kind==1 {return identifier(token.value,false,false,profile);}
    if token.kind==2 {return identifier(token.value,false,false,profile).concat([40]);}
    if token.kind==3 {return one(64).concat(identifier(token.value,false,false,profile));}
    if token.kind==4 {return one(35).concat(identifier(token.value,token.flags==0,false,profile));}
    if token.kind==5 {return one(34).concat(string(token.value,false)).concat([34]);}
    if token.kind==7 {let prefix:List<u32>=[117,114,108,40];return prefix.concat(string(token.value,true)).concat([41]);}
    if token.kind==9 {return if token.value==[92] {[92,10]} else {token.value};}
    if token.kind==10 {return token.number;}
    if token.kind==11 {return token.number.concat([37]);}
    if token.kind==12 {return token.number.concat(identifier(token.value,false,components.lower(token.value.take(1))==[101],profile));}
    return if token.kind==13 {[32]} else {punctuation(token.kind)};
}
fn delim(token:components.Token,value:u32)->Bool {return token.kind==9 && token.value==[value];}
fn numeric(token:components.Token)->Bool {return token.kind>=10 && token.kind<=12;}
fn named(token:components.Token)->Bool {return token.kind==1 || token.kind==2 || token.kind==7 || token.kind==8;}
fn separator(left:components.Token,right:components.Token)->Bool {
    let identifier=named(right) || numeric(right) || delim(right,45) || right.kind==15;
    if left.kind==1 {return identifier || right.kind==21;}
    if left.kind==3 || left.kind==4 || left.kind==12 || delim(left,35) || delim(left,45) {return identifier;}
    if left.kind==10 {return named(right) || numeric(right) || right.kind==15 || delim(right,37);}
    if delim(left,64) {return named(right) || delim(right,45) || right.kind==15;}
    if delim(left,46) || delim(left,43) {return numeric(right);}
    return delim(left,47) && delim(right,42);
}
fn url_function(token:components.Token)->Bool {return token.kind==2 && components.lower(token.value)==[117,114,108];}
fn separator_all(left:components.Token,right:components.Token)->Bool {
    return left.kind!=0 && left.kind!=13 && right.kind!=13 && !(url_function(left) && right.kind==5);
}
fn writing_step(tokens:List<components.Token>,profile:lexer.Profile,limit:u32,all:Bool,index:u32,state:Writing)->Writing {
    if state.failed {return state;}
    let token=tokens.at_or(index,components.empty_token());let previous=if index==0 {components.empty_token()} else {tokens.at_or(index-1,components.empty_token())};
    let insert=if all {separator_all(previous,token)} else {separator(previous,token)};
    let prefix:List<u32>=if insert {[47,42,42,47]} else {[]};
    let text=prefix.concat(atom(token,profile));
    return if length(text)>limit || length(state.text)>limit-length(text) {Writing{..state,failed:true}} else {Writing{text:state.text.concat(text),failed:false}};
}
fn writing(tokens:List<components.Token>,profile:lexer.Profile,limit:u32,all:Bool)->Writing {
    return foldl(components.range(length(tokens)),Writing{text:[],failed:false},fn(index)=>fn(state)=>writing_step(tokens,profile,limit,all,index,state));
}
fn token_valid(token:components.Token)->Bool {
    return token.kind>=1 && token.kind<=24 && token.kind!=6 && token.kind!=8 && token.flags<=1 &&
        components.units(token.value) && components.units(token.number) &&
        (token.kind!=13 || length(token.value)>0 && foldl(token.value,true,fn(unit)=>fn(valid)=>valid && chars.whitespace(unit)));
}
fn signature(token:components.Token)->Signature {return Signature{kind:token.kind,value:if token.kind==13 {[32]} else {token.value},number:token.number,flags:token.flags};}
fn signatures(tokens:List<components.Token>)->List<Signature> {
    return foldl(tokens,[],fn(token)=>fn(result)=>append_signature(result,token));
}
fn append_signature(result:List<Signature>,token:components.Token)->List<Signature> {
    return if token.kind==13 && result.at_or(if length(result)>0 {length(result)-1} else {0},Signature{kind:0,value:[],number:[],flags:0}).kind==13 {result} else {result.concat([signature(token)])};
}
fn matches(tokens:List<components.Token>,text:List<u32>,profile:lexer.Profile,limits:lexer.Limits)->Bool {
    return lexer.tokenize(text,profile,limits).fold(fn(result)=>signatures(result.tokens)==signatures(tokens),fn(error)=>false);
}
fn serialize(tokens:List<components.Token>,profile:lexer.Profile,limits:lexer.Limits)->Result<List<u32>,Failure> {
    if limits.input==0 || limits.input>8000000 || limits.tokens==0 || limits.tokens>65535 {return Err(Failure.InvalidInput);}
    if length(tokens)>limits.tokens {return Err(Failure.Budget);}
    let cost=foldl(tokens,word_widen_u32_to_u64(0),fn(token)=>fn(total)=>total+word_widen_u32_to_u64(length(token.value))+word_widen_u32_to_u64(length(token.number))+16);
    if cost>limits.work || cost>word_widen_u32_to_u64(limits.input)*16 {return Err(Failure.Budget);}
    if !foldl(tokens,true,fn(token)=>fn(valid)=>valid && token_valid(token)) {return Err(Failure.InvalidInput);}
    let preferred=writing(tokens,profile,limits.input,false);
    if preferred.failed {return Err(Failure.Budget);}
    if matches(tokens,preferred.text,profile,limits) {return Ok(preferred.text);}
    // This handles longer lexical interactions (for example a CDO spanning
    // several delimiter tokens) while retaining the same semantic token list.
    let separated=writing(tokens,profile,limits.input,true);
    return if separated.failed {Err(Failure.Budget)} else {if matches(tokens,separated.text,profile,limits) {Ok(separated.text)} else {Err(Failure.Unrepresentable)}};
}
