module Ink.Web.CSSComponents;
import "text.ink" as text;

// CSS Syntax token kinds1..24. Comments are consumed by the lexer, not
// concatenated into adjacent tokens. Raw spelling and decoded token value are
// separate; substitution replaces whole tokens rather than source strings.
record Token { kind:u32, raw:List<u32>, value:List<u32>, number:List<u32>, flags:u32, }
record Open { index:u32, closing:u32, }
record Indexing { stack:List<Open>, mates:List<u32>, valid:Bool, }
record Indexed { tokens:List<Token>, mates:List<u32>, }
record Scan { cursor:u32, found:Option<u32>, }
record Arguments { valid:Bool, first:List<Token>, fallback:List<Token>, has_fallback:Bool, }
enum Failure { InvalidTokens, Budget, }
fn empty_token()->Token {return Token{kind:0,raw:[],value:[],number:[],flags:0};}
fn range(end:u32)->List<u32> {return repeat_until(end,[],fn(result)=>false,fn(index)=>fn(result)=>result.concat([index]));}
fn lower(value:List<u32>)->List<u32> {return value.map(fn(unit)=>if unit>=65 && unit<=90 {unit+32} else {unit});}
fn units(value:List<u32>)->Bool {return foldl(value,true,fn(unit)=>fn(valid)=>valid && unit<=65535);}
fn custom_name(value:List<u32>)->Bool {return length(value)>2 && value.take(2)==[45,45] && units(value);}
fn closing(kind:u32)->u32 {return if kind==2 || kind==21 {22} else {if kind==19 {20} else {if kind==23 {24} else {0}}};}
fn is_close(kind:u32)->Bool {return kind==20 || kind==22 || kind==24;}
fn index_step(tokens:List<Token>,index:u32,state:Indexing)->Indexing {
    let token=tokens.at_or(index,empty_token());
    if token.kind<1 || token.kind>24 || token.flags>1 || length(token.raw)==0 || !units(token.raw) || !units(token.value) || !units(token.number) || token.kind==6 || token.kind==8 {return Indexing{..state,valid:false};}
    if closing(token.kind)>0 {return Indexing{..state,stack:state.stack.concat([Open{index:index,closing:closing(token.kind)}])};}
    if !is_close(token.kind) {return state;}
    if length(state.stack)==0 {return Indexing{..state,valid:false};}
    let open=state.stack.at_or(length(state.stack)-1,Open{index:0,closing:0});
    return Indexing{stack:state.stack.take(length(state.stack)-1),mates:buffer(state.mates).set(open.index,index).set(index,open.index).freeze(),valid:state.valid && open.closing==token.kind};
}
fn index(tokens:List<Token>)->Result<Indexed,Failure> {
    if length(tokens)>65535 {return Err(Failure.Budget);}
    let state=foldl(range(length(tokens)),Indexing{stack:[],mates:tokens.map(fn(token)=>4294967295),valid:true},fn(index)=>fn(state)=>index_step(tokens,index,state));
    return if state.valid && length(state.stack)==0 {Ok(Indexed{tokens:tokens,mates:state.mates})} else {Err(Failure.InvalidTokens)};
}
fn trim(tokens:List<Token>)->List<Token> {
    let zero:u32=0;
    let first=repeat_until(length(tokens),zero,fn(index)=>tokens.at_or(index,empty_token()).kind!=13,fn(index)=>fn(count)=>count+1);
    let rest=tokens.drop(first);
    let last=repeat_until(length(rest),zero,fn(index)=>rest.at_or(length(rest)-index-1,empty_token()).kind!=13,fn(index)=>fn(count)=>count+1);
    return rest.take(length(rest)-last);
}
fn keyword(tokens:List<Token>)->u32 {
    let value=trim(tokens);let token=value.at_or(0,empty_token());
    if length(value)!=1 || token.kind!=1 {return 0;}
    let word=lower(token.value);
    return if word==text.code_units("initial") {1} else {if word==text.code_units("inherit") {2} else {if word==text.code_units("unset") {3} else {if word==text.code_units("revert") {4} else {if word==text.code_units("revert-layer") {5} else {if word==text.code_units("revert-rule") {6} else {0}}}}}};
}
fn name(tokens:List<Token>)->Option<List<u32>> {
    let value=trim(tokens);let token=value.at_or(0,empty_token());
    return if length(value)==1 && token.kind==1 && custom_name(token.value) {Some(token.value)} else {None};
}
fn scan_comma(indexed:Indexed,state:Scan)->Scan {
    let token=indexed.tokens.at_or(state.cursor,empty_token());
    return if token.kind==18 {Scan{cursor:state.cursor+1,found:Some(state.cursor)}} else {
        Scan{cursor:if closing(token.kind)>0 {indexed.mates.at_or(state.cursor,state.cursor)+1} else {state.cursor+1},found:None}
    };
}
fn unwrap(tokens:List<Token>)->List<Token> {
    let value=trim(tokens);
    return index(value).fold(fn(indexed)=>if value.at_or(0,empty_token()).kind==23 && indexed.mates.at_or(0,4294967295)==length(value)-1 {value.drop(1).take(length(value)-2)} else {tokens},fn(error)=>tokens);
}
fn arguments(tokens:List<Token>)->Arguments {
    return index(tokens).fold(fn(indexed)=>arguments_indexed(indexed),fn(error)=>Arguments{valid:false,first:[],fallback:[],has_fallback:false});
}
fn arguments_indexed(indexed:Indexed)->Arguments {
    let zero:u32=0;
    let comma=repeat_until(length(indexed.tokens),Scan{cursor:zero,found:None},fn(state)=>state.cursor>=length(indexed.tokens) || state.found!=None,fn(index)=>fn(state)=>scan_comma(indexed,state)).found;
    return comma.fold(fn(at)=>Arguments{valid:length(trim(indexed.tokens.take(at)))>0,first:indexed.tokens.take(at),fallback:indexed.tokens.drop(at+1),has_fallback:true},
        fn(unit)=>Arguments{valid:length(trim(indexed.tokens))>0,first:indexed.tokens,fallback:[],has_fallback:false});
}
fn declaration_step(indexed:Indexed,literal_names:Bool,index:u32,valid:Bool)->Bool {
    let token=indexed.tokens.at_or(index,empty_token());
    if token.kind==2 && lower(token.value)==text.code_units("var") {
        let args=arguments(indexed.tokens.drop(index+1).take(indexed.mates.at_or(index,index)-index-1));
        return valid && (!literal_names || args.valid && name(args.first)!=None);
    }
    return valid;
}
fn top_step(indexed:Indexed,state:Scan)->Scan {
    let token=indexed.tokens.at_or(state.cursor,empty_token());
    return if token.kind==17 || token.kind==9 && token.value==[33] {Scan{cursor:state.cursor,found:Some(state.cursor)}} else {
        Scan{cursor:if closing(token.kind)>0 {indexed.mates.at_or(state.cursor,state.cursor)+1} else {state.cursor+1},found:None}
    };
}
fn declaration(tokens:List<Token>,literal_names:Bool)->Bool {
    return index(tokens).fold(fn(indexed)=>declaration_indexed(indexed,literal_names),fn(error)=>false);
}
fn declaration_indexed(indexed:Indexed,literal_names:Bool)->Bool {
    let zero:u32=0;
    let top=repeat_until(length(indexed.tokens),Scan{cursor:zero,found:None},fn(state)=>state.cursor>=length(indexed.tokens) || state.found!=None,fn(index)=>fn(state)=>top_step(indexed,state));
    return top.found==None && foldl(range(length(indexed.tokens)),true,fn(index)=>fn(valid)=>declaration_step(indexed,literal_names,index,valid));
}
