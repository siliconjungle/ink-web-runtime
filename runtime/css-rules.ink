module Ink.Web.CSSRules;
import "css-parser.ink" as parser;
import "css-components.ink" as components;
import "css-lexer.ink" as lexer;

// Modes returned by the ordinary context grammar: 0 reject; 1 opaque block;
// 2 mixed declarations/rules; 3 rules only; 4 declaration-list (discard at-rules).
// These callbacks are required. Syntax alone cannot admit arbitrary CSS rules.
record Context { parent:u32, kind:u32, name:List<u32>, mode:u32, }
record Rule { kind:u32, name:List<u32>, prelude:List<u32>, block:u32, start:u32, end:u32, parent:u32, }
record Declaration { parent:u32, group:u32, value:parser.Declaration, }
record Entry { kind:u32, parent:u32, index:u32, group:u32, }
record Sheet { values:parser.Values, rules:List<Rule>, declarations:List<Declaration>, order:List<Entry>, discarded:u32, }
record Frame { parent:u32, cursor:u32, end:u32, mode:u32, group:u32, }
record Request { kind:u32, rule:Rule, declaration:parser.Declaration, start:u32, end:u32, }
record Machine { sheet:Sheet, frames:List<Frame>, remaining:u32, depth:u32, failure:Option<parser.Failure>, pending:Request, }
record Found { cursor:u32, block:u32, next:u32, valid:Bool, }

fn empty_rule()->Rule {return Rule{kind:0,name:[],prelude:[],block:parser.missing(),start:0,end:0,parent:parser.missing()};}
fn empty_declaration()->parser.Declaration {return parser.Declaration{name:[],important:false,value:[],start:0,end:0,raw_start:0,raw_end:0,value_valid:false};}
fn empty_request()->Request {return Request{kind:0,rule:empty_rule(),declaration:empty_declaration(),start:0,end:0};}
fn frame(state:Machine)->Frame {return state.frames.at_or(length(state.frames)-1,Frame{parent:parser.missing(),cursor:0,end:0,mode:0,group:0});}
fn context(state:Machine,current:Frame)->Context {
    let rule=state.sheet.rules.at_or(current.parent,empty_rule());
    return Context{parent:current.parent,kind:rule.kind,name:rule.name,mode:current.mode};
}
fn replace_frame(state:Machine,current:Frame)->Machine {return Machine{..state,frames:buffer(state.frames).set(length(state.frames)-1,current).freeze()};}
fn advance(state:Machine,current:Frame,next:u32,barrier:Bool,discarded:Bool)->Machine {
    let moved=replace_frame(state,Frame{..current,cursor:next,group:current.group+if barrier {1} else {0}});
    return Machine{..moved,sheet:Sheet{..state.sheet,discarded:state.sheet.discarded+if discarded {1} else {0}}};
}
fn block_end(values:parser.Values,open:u32)->u32 {
    let close=values.mates.at_or(open,parser.missing());
    return if close==parser.missing() {length(values.source.tokens)} else {close};
}
fn find_rule(values:parser.Values,start:u32,end:u32,at_rule:Bool,nested:Bool)->Found {
    let begin=start+if at_rule {1} else {0};
    let cursor=repeat_until(length(values.source.tokens)+1,begin,fn(cursor)=>cursor>=end || parser.token(values,cursor).kind==23 || (at_rule || nested) && parser.token(values,cursor).kind==17,fn(index)=>fn(cursor)=>values.after.at_or(cursor,cursor+1));
    let block=cursor<end && parser.token(values,cursor).kind==23;
    return Found{cursor:cursor,block:if block {cursor} else {parser.missing()},next:if cursor>=end {end} else {values.after.at_or(cursor,cursor+1)},valid:at_rule || block};
}
fn custom_rule_prefix(values:parser.Values,start:u32,end:u32)->Bool {
    let name=parser.token(values,start);
    if name.kind!=1 || end<=start+1 {return false;}
    let colon=parser.skip_whitespace(values,start+1,end);
    return name.kind==1 && length(name.value)>=2 && name.value.take(2)==[45,45] && colon<end && parser.token(values,colon).kind==16;
}
fn make_rule(values:parser.Values,current:Frame,start:u32,found:Found,at_rule:Bool)->Rule {
    return Rule{kind:if at_rule {1} else {2},name:if at_rule {parser.token(values,start).value} else {[]},prelude:parser.roots(values,start+if at_rule {1} else {0},found.cursor),block:found.block,start:start,end:found.next,parent:current.parent};
}
fn append_rule(state:Machine,current:Frame,rule:Rule,mode:u32)->Machine {
    let index=length(state.sheet.rules);
    let moved=advance(state,current,rule.end,true,false);
    let added=Machine{..moved,sheet:Sheet{..moved.sheet,rules:moved.sheet.rules.concat([rule]),order:moved.sheet.order.concat([Entry{kind:1,parent:current.parent,index:index,group:current.group}])}};
    if rule.block==parser.missing() || mode==1 {return added;}
    if length(added.frames)>=added.depth {return Machine{..added,failure:Some(parser.Failure.Budget)};}
    return Machine{..added,frames:added.frames.concat([Frame{parent:index,cursor:rule.block+1,end:block_end(state.sheet.values,rule.block),mode:mode,group:0}])};
}
fn consume_rule(state:Machine,current:Frame,start:u32,at_rule:Bool)->Machine {
    let values=state.sheet.values;let nested=current.parent!=parser.missing();
    let found=find_rule(values,start,current.end,at_rule,nested);
    if !found.valid {return advance(state,current,found.next,false,true);}
    if !at_rule && custom_rule_prefix(values,start,found.cursor) {
        let end=if nested {parser.end_declaration(values,start,true)} else {found.next};
        return advance(state,current,if end<current.end && parser.token(values,end).kind==17 {end+1} else {end},false,true);
    }
    let rule=make_rule(values,current,start,found,at_rule);
    return Machine{..state,pending:Request{kind:1,rule:rule,declaration:empty_declaration(),start:start,end:found.cursor}};
}
fn append_declaration(state:Machine,current:Frame,next:u32,value:parser.Declaration)->Machine {
    let index=length(state.sheet.declarations);let moved=advance(state,current,next,false,false);
    return Machine{..moved,sheet:Sheet{..moved.sheet,declarations:moved.sheet.declarations.concat([Declaration{parent:current.parent,group:current.group,value:value}]),order:moved.sheet.order.concat([Entry{kind:2,parent:current.parent,index:index,group:current.group}])}};
}
fn candidate_result(state:Machine,start:u32,end:u32,item:parser.Declaration)->Machine {
    return Machine{..state,pending:Request{kind:2,rule:empty_rule(),declaration:item,start:start,end:end}};
}
fn declaration_failed(state:Machine,current:Frame,start:u32,end:u32)->Machine {
    return if current.mode==4 {advance(state,current,if end<current.end {end+1} else {end},false,true)} else {consume_rule(state,current,start,false)};
}
fn contents_step(state:Machine)->Machine {
    let current=frame(state);let values=state.sheet.values;let start=parser.skip_whitespace(values,current.cursor,current.end);
    if start>=current.end {return Machine{..state,frames:state.frames.take(length(state.frames)-1)};}
    let kind=parser.token(values,start).kind;
    if current.parent==parser.missing() && (kind==14 || kind==15) || current.mode!=3 && kind==17 {return advance(state,current,start+1,false,false);}
    if kind==3 {
        if current.mode==4 {let found=find_rule(values,start,current.end,true,true);return advance(state,current,found.next,true,true);}
        return consume_rule(state,current,start,true);
    }
    if current.mode==3 {return consume_rule(state,current,start,false);}
    let end=parser.end_declaration(values,start,true);
    return parser.candidate(values,start,end).fold(fn(item)=>candidate_result(state,start,end,item),fn(unit)=>declaration_failed(state,current,start,end));
}
fn done(state:Machine)->Bool {return state.failure!=None || length(state.frames)==0;}
fn step(state:Machine)->Machine {
    if done(state) || state.pending.kind!=0 {return state;}
    if state.remaining==0 {return Machine{..state,failure:Some(parser.Failure.Budget)};}
    return contents_step(Machine{..state,remaining:state.remaining-1});
}
// Resolve one ordinary grammar request. This is an internal trusted-state API,
// not a claim that arbitrary serialized continuations have been validated.
fn resolve(state:Machine,decision:u32)->Machine {
    if done(state) || state.pending.kind==0 {return state;}
    if state.remaining==0 {return Machine{..state,failure:Some(parser.Failure.Budget)};}
    let request=state.pending;let current=frame(state);
    let cleared=Machine{..state,remaining:state.remaining-1,pending:empty_request()};
    if request.kind==1 {
        if decision>4 {return Machine{..cleared,failure:Some(parser.Failure.InvalidInput)};}
        return if decision==0 {advance(cleared,current,request.rule.end,true,true)} else {append_rule(cleared,current,request.rule,decision)};
    }
    if request.kind!=2 || decision>1 {return Machine{..cleared,failure:Some(parser.Failure.InvalidInput)};}
    return if decision==1 && request.declaration.value_valid {append_declaration(cleared,current,if request.end<current.end {request.end+1} else {request.end},request.declaration)} else {declaration_failed(cleared,current,request.start,request.end)};
}
fn drive_step(state:Machine,declaration_grammar:fn(Context,parser.Declaration)->Bool,rule_grammar:fn(Context,Rule)->u32)->Machine {
    if done(state) {return state;}
    if state.pending.kind==0 {return step(state);}
    let current=context(state,frame(state));
    let decision=if state.pending.kind==1 {rule_grammar(current,state.pending.rule)} else {if declaration_grammar(current,state.pending.declaration) {1} else {0}};
    return resolve(state,decision);
}
fn begin(values:parser.Values,limits:parser.Limits)->Machine {
    return Machine{sheet:Sheet{values:values,rules:[],declarations:[],order:[],discarded:0},frames:[Frame{parent:parser.missing(),cursor:0,end:length(values.source.tokens),mode:3,group:0}],remaining:limits.steps,depth:limits.depth,pending:empty_request(),failure:if limits.depth==0 || limits.depth>65535 || limits.steps==0 {Some(parser.Failure.InvalidInput)} else {None}};
}
fn run(state:Machine,declaration_grammar:fn(Context,parser.Declaration)->Bool,rule_grammar:fn(Context,Rule)->u32)->Machine {
    return repeat_until(state.remaining,state,fn(state)=>done(state),fn(index)=>fn(state)=>drive_step(state,declaration_grammar,rule_grammar));
}
fn output(state:Machine)->Result<Sheet,parser.Failure> {return state.failure.fold(fn(error)=>Err(error),fn(unit)=>if length(state.frames)>0 {Err(if state.remaining==0 {parser.Failure.Budget} else {parser.Failure.InvalidState})} else {Ok(state.sheet)});}
fn parsed(values:parser.Values,limits:parser.Limits,declaration_grammar:fn(Context,parser.Declaration)->Bool,rule_grammar:fn(Context,Rule)->u32)->Result<Sheet,parser.Failure> {
    return output(run(begin(values,limits),declaration_grammar,rule_grammar));
}
fn parse_stylesheet(input:List<u32>,profile:lexer.Profile,limits:parser.Limits,declaration_grammar:fn(Context,parser.Declaration)->Bool,rule_grammar:fn(Context,Rule)->u32)->Result<Sheet,parser.Failure> {
    return parser.parse(input,profile,limits).fold(fn(values)=>parsed(values,limits,declaration_grammar,rule_grammar),fn(error)=>Err(error));
}
