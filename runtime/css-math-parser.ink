module Ink.Web.CSSMathParser;
import "css-math-types.ink" as types;
import "css-value-grammar.ink" as grammar;
import "css-components.ink" as components;
import "text.ink" as text;

// A bounded explicit shunting-yard machine. Node kinds0 none,1 numeric leaf,
// 2 constant,3 add,4 subtract,5 multiply,6 divide,7 parentheses,11..31 functions.
// Spans address the filtered input tokens, not source UTF-16. Raw leaf tokens,
// constants, operators, arguments and rounding strategies are preserved.
// No numeric simplification, evaluation, rounding or range clamping occurs here.
record Limits { tokens:u32, nodes:u32, depth:u32, arguments:u32, steps:u32, }
record Node { kind:u32, children:List<u32>, token:components.Token, signature:types.Signature, start:u32, end:u32, option:u32, }
record Calculation { nodes:List<Node>, root:u32, start:u32, end:u32, context:types.Context, }
record Frame { start:u32, end:u32, kind:u32, values:List<u32>, operators:List<u32>, arguments:List<u32>, expect_value:Bool, strategy:u32, strategy_pending:Bool, has_strategy:Bool, }
enum Failure { InvalidInput, Syntax, Type, Budget, Unsupported, }
record Machine { input:grammar.Input, context:types.Context, limits:Limits, cursor:u32, start:u32, remaining:u32, nodes:List<Node>, frames:List<Frame>, result:Option<Calculation>, failure:Option<Failure>, }
fn default_limits()->Limits {return Limits{tokens:65535,nodes:65535,depth:4096,arguments:4096,steps:1000000};}
fn empty_node()->Node {return Node{kind:0,children:[],token:components.empty_token(),signature:types.number(),start:0,end:0,option:0};}
fn node(state:Machine,index:u32)->Node {return state.nodes.at_or(index,empty_node());}
fn frame(start:u32,end:u32,kind:u32)->Frame {return Frame{start:start,end:end,kind:kind,values:[],operators:[],arguments:[],expect_value:true,strategy:0,strategy_pending:false,has_strategy:false};}
fn top(state:Machine)->Frame {return state.frames.at_or(length(state.frames)-1,frame(0,0,0));}
fn failed(state:Machine,error:Failure)->Machine {return Machine{..state,failure:Some(error)};}
fn replaced(state:Machine,item:Frame)->Machine {return Machine{..state,frames:state.frames.take(length(state.frames)-1).concat([item])};}
fn valid_limits(limits:Limits)->Bool {return limits.tokens>0 && limits.tokens<=65535 && limits.nodes>0 && limits.nodes<=65535 && limits.depth>0 && limits.depth<=65535 && limits.arguments>0 && limits.arguments<=65535 && limits.steps>0;}
fn begin(input:grammar.Input,start:u32,context:types.Context,limits:Limits)->Machine {
    let token=input.tokens.at_or(start,components.empty_token());let kind=types.function_name(token.value);let end=input.after.at_or(start,0);
    let error:Option<Failure>=if !valid_limits(limits) || !types.valid_context(context) || !grammar.valid_input(input,grammar.default_limits()) || start>=length(input.tokens) {Some(Failure.InvalidInput)} else {if length(input.tokens)>limits.tokens {Some(Failure.Budget)} else {if token.kind!=2 {Some(Failure.Syntax)} else {if kind==0 {Some(Failure.Unsupported)} else {if end<=start+1 || end>length(input.tokens) || input.tokens.at_or(end-1,components.empty_token()).kind!=22 {Some(Failure.Syntax)} else {None}}}}};
    return Machine{input:input,context:context,limits:limits,cursor:start+1,start:start,remaining:limits.steps,nodes:[],frames:if error==None {[frame(start,end-1,kind)]} else {[]},result:None,failure:error};
}
fn done(state:Machine)->Bool {return state.result!=None || state.failure!=None;}
fn pushed_value(state:Machine,value:Node)->Machine {
    if length(state.nodes)>=state.limits.nodes {return failed(state,Failure.Budget);}
    let current=top(state);let next=replaced(state,Frame{..current,values:current.values.concat([length(state.nodes)]),expect_value:false});
    return Machine{..next,nodes:state.nodes.concat([value]),cursor:state.cursor+1};
}
fn leaf(state:Machine,kind:u32,signature:types.Signature,option:u32)->Machine {return pushed_value(state,Node{kind:kind,children:[],token:state.input.tokens.at_or(state.cursor,components.empty_token()),signature:signature,start:state.cursor,end:state.cursor+1,option:option});}
fn type_error(error:types.Failure)->Failure {return if error==types.Failure.UnsupportedFunction {Failure.Unsupported} else {if error==types.Failure.InvalidFunction {Failure.Syntax} else {Failure.Type}};}
fn constant(name:List<u32>)->u32 {let lower=components.lower(name);return if lower==text.code_units("e") {1} else {if lower==text.code_units("pi") {2} else {if lower==text.code_units("infinity") {3} else {if lower==text.code_units("-infinity") {4} else {if lower==text.code_units("nan") {5} else {0}}}}};}
fn strategy(name:List<u32>)->u32 {let lower=components.lower(name);return if lower==text.code_units("nearest") {1} else {if lower==text.code_units("up") {2} else {if lower==text.code_units("down") {3} else {if lower==text.code_units("to-zero") {4} else {if lower==text.code_units("line-width") {5} else {0}}}}};}
fn identifier(state:Machine,token:components.Token)->Machine {
    let current=top(state);let option=strategy(token.value);let keyword=constant(token.value);
    if current.kind==5 && length(current.arguments)==0 && length(current.values)==0 && !current.has_strategy && option>0 {let next=replaced(state,Frame{..current,strategy:option-1,strategy_pending:true});return Machine{..next,cursor:state.cursor+1};}
    if keyword>0 {return leaf(state,2,types.number(),keyword);}
    if components.lower(token.value)==text.code_units("none") && current.kind==4 && (length(current.arguments)==0 || length(current.arguments)==2) && length(current.values)==0 {return leaf(state,0,types.number(),0);}
    return failed(state,Failure.Syntax);
}
fn opened(state:Machine,token:components.Token)->Machine {
    let kind=if token.kind==21 {0} else {types.function_name(token.value)};let end=state.input.after.at_or(state.cursor,0);
    if token.kind==2 && kind==0 {return failed(state,Failure.Unsupported);}
    if end<=state.cursor+1 || end-1>top(state).end || state.input.tokens.at_or(end-1,components.empty_token()).kind!=22 {return failed(state,Failure.Syntax);}
    if length(state.frames)>=state.limits.depth {return failed(state,Failure.Budget);}
    return Machine{..state,cursor:state.cursor+1,frames:state.frames.concat([frame(state.cursor,end-1,kind)])};
}
fn operand(state:Machine,token:components.Token)->Machine {
    if token.kind==10 || token.kind==11 || token.kind==12 {return types.terminal(token,state.context).fold(fn(signature)=>leaf(state,1,signature,0),fn(error)=>failed(state,type_error(error)));}
    if token.kind==1 {return identifier(state,token);}
    if token.kind==2 || token.kind==21 {return opened(state,token);}
    return failed(state,Failure.Syntax);
}
fn operator(token:components.Token)->u32 {return if token.kind!=9 {0} else {if token.value==[43] {3} else {if token.value==[45] {4} else {if token.value==[42] {5} else {if token.value==[47] {6} else {0}}}}};}
fn spaced(input:grammar.Input,cursor:u32)->Bool {
    if cursor==0 || cursor+1>=length(input.source) {return false;}
    let before=input.source.at_or(cursor-1,4294967295);let at=input.source.at_or(cursor,4294967295);let after=input.source.at_or(cursor+1,4294967295);
    return before<4294967295 && at<4294967295 && after<4294967295 && word_widen_u32_to_u64(at)>word_widen_u32_to_u64(before)+1 && word_widen_u32_to_u64(after)>word_widen_u32_to_u64(at)+1;
}
fn reduced(state:Machine,current:Frame,kind:u32,left:Node,right:Node,signature:types.Signature)->Machine {
    let count=length(current.values);let value=Node{kind:kind,children:current.values.drop(count-2),token:components.empty_token(),signature:signature,start:left.start,end:right.end,option:0};
    let next=replaced(state,Frame{..current,values:current.values.take(count-2).concat([length(state.nodes)]),operators:current.operators.take(length(current.operators)-1)});
    return if length(state.nodes)>=state.limits.nodes {failed(state,Failure.Budget)} else {Machine{..next,nodes:state.nodes.concat([value])}};
}
fn reduce(state:Machine)->Machine {
    let current=top(state);let count=length(current.values);let kind=current.operators.at_or(length(current.operators)-1,0);
    if count<2 || kind<3 || kind>6 {return failed(state,Failure.Syntax);}
    let left=node(state,current.values.at_or(count-2,0));let right=node(state,current.values.at_or(count-1,0));
    if left.kind==0 || right.kind==0 {return failed(state,Failure.Syntax);}
    let result=if kind<5 {types.add(left.signature,right.signature)} else {if kind==5 {types.multiply(left.signature,right.signature)} else {types.divide(left.signature,right.signature)}};
    return result.fold(fn(signature)=>reduced(state,current,kind,left,right,signature),fn(error)=>failed(state,type_error(error)));
}
fn operation(state:Machine,kind:u32)->Machine {
    let current=top(state);let last=current.operators.at_or(length(current.operators)-if length(current.operators)>0 {1} else {0},0);
    if kind<5 && !spaced(state.input,state.cursor) {return failed(state,Failure.Syntax);}
    if length(current.operators)>0 && (last>=5 || kind<5) {return reduce(state);}
    let next=replaced(state,Frame{..current,operators:current.operators.concat([kind]),expect_value:true});return Machine{..next,cursor:state.cursor+1};
}
fn argument_node(state:Machine,index:u32)->types.Argument {let value=node(state,index);return types.Argument{signature:value.signature,none:value.kind==0};}
fn completed(state:Machine,current:Frame,arguments:List<u32>,signature:types.Signature)->Machine {
    if length(state.nodes)>=state.limits.nodes {return failed(state,Failure.Budget);}
    let value=Node{kind:if current.kind==0 {7} else {current.kind+10},children:arguments,token:state.input.tokens.at_or(current.start,components.empty_token()),signature:signature,start:current.start,end:state.cursor+1,option:current.strategy};let root=length(state.nodes);let nodes=state.nodes.concat([value]);let frames=state.frames.take(length(state.frames)-1);
    if length(frames)==0 {return Machine{..state,nodes:nodes,frames:frames,cursor:state.cursor+1,result:Some(Calculation{nodes:nodes,root:root,start:state.start,end:state.cursor+1,context:state.context})};}
    let parent=frames.at_or(length(frames)-1,frame(0,0,0));
    return Machine{..state,nodes:nodes,cursor:state.cursor+1,frames:frames.take(length(frames)-1).concat([Frame{..parent,values:parent.values.concat([root]),expect_value:false}])};
}
fn close(state:Machine)->Machine {
    let current=top(state);let arguments=current.arguments.concat(current.values);
    if current.end!=state.cursor || length(current.values)!=1 || current.kind==0 && length(current.arguments)>0 {return failed(state,Failure.Syntax);}
    if length(arguments)>state.limits.arguments {return failed(state,Failure.Budget);}
    if current.kind==0 {return completed(state,current,arguments,node(state,current.values.at_or(0,0)).signature);}
    return types.function_type(current.kind,arguments.map(fn(index)=>argument_node(state,index)),state.context,current.strategy).fold(fn(signature)=>completed(state,current,arguments,signature),fn(error)=>failed(state,type_error(error)));
}
fn comma(state:Machine)->Machine {
    let current=top(state);
    if current.kind==0 || length(current.values)!=1 {return failed(state,Failure.Syntax);}
    if length(current.arguments)+1>=state.limits.arguments {return failed(state,Failure.Budget);}
    let next=replaced(state,Frame{..current,arguments:current.arguments.concat(current.values),values:[],expect_value:true});return Machine{..next,cursor:state.cursor+1};
}
fn ready(state:Machine,token:components.Token)->Machine {
    let current=top(state);let kind=operator(token);
    if kind>0 {return operation(state,kind);}
    if token.kind==18 || token.kind==22 {
        if length(current.operators)>0 {return reduce(state);}
        return if token.kind==18 {comma(state)} else {close(state)};
    }
    return failed(state,Failure.Syntax);
}
fn advance(state:Machine)->Machine {
    if length(state.frames)==0 || state.cursor>top(state).end {return failed(state,Failure.Syntax);}
    let current=top(state);let token=state.input.tokens.at_or(state.cursor,components.empty_token());
    if current.strategy_pending {return if token.kind==18 {Machine{..replaced(state,Frame{..current,strategy_pending:false,has_strategy:true}),cursor:state.cursor+1}} else {failed(state,Failure.Syntax)};}
    return if current.expect_value {operand(state,token)} else {ready(state,token)};
}
fn step(state:Machine)->Machine {return if done(state) {state} else {if state.remaining==0 {failed(state,Failure.Budget)} else {advance(Machine{..state,remaining:state.remaining-1})}};}
fn run(state:Machine)->Machine {let final=repeat_until(state.remaining,state,fn(state)=>done(state),fn(index)=>fn(state)=>step(state));return if done(final) {final} else {step(final)};}
fn output(state:Machine)->Result<Calculation,Failure> {return state.failure.fold(fn(error)=>Err(error),fn(unit)=>state.result.fold(fn(value)=>Ok(value),fn(unit)=>Err(Failure.InvalidInput)));}
fn parse(input:grammar.Input,start:u32,context:types.Context,limits:Limits)->Result<Calculation,Failure> {return output(run(begin(input,start,context,limits)));}
