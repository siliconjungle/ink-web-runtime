module Ink.Web.CSSValueGrammar;
import "css-components.ink" as components;
import "css-parser.ink" as parser;

// Grammar kinds:1 keyword,2 at-keyword,3 function-open,4 literal punctuation,
// 5 external type/range predicate,6 sequence,7 alternative,8 &&,9 ||,
// 10 repetition,11 nonempty group,12 reference. Unknown types are requests,
// never silently treated as mismatches. These are trusted internal states.
record Node { kind:u32, name:List<u32>, children:List<u32>, min:u32, max:u32, comma:Bool, range:List<u32>, }
record Graph { nodes:List<Node>, root:u32, }
record Input { tokens:List<components.Token>, after:List<u32>, source:List<u32>, }
record Limits { nodes:u32, tokens:u32, steps:u32, paths:u32, depth:u32, captures:u32, repetitions:u32, }
record Capture { node:u32, start:u32, end:u32, }
record Task { kind:u32, node:u32, remaining:List<u32>, count:u32, start:u32, }
record Branch { cursor:u32, tasks:List<Task>, captures:List<Capture>, }
record Request { node:u32, cursor:u32, branch:Branch, }
record Match { matched:Bool, captures:List<Capture>, }
enum Failure { InvalidGrammar, InvalidInput, InvalidResolution, Budget, Unsupported, }
record Machine { graph:Graph, input:Input, limits:Limits, remaining:u32, branches:List<Branch>, pending:Option<Request>, result:Option<Match>, failure:Option<Failure>, unsupported:Bool, }

fn unbounded()->u32 {return 4294967295;}
fn default_limits()->Limits {return Limits{nodes:65535,tokens:65535,steps:1000000,paths:4096,depth:4096,captures:65535,repetitions:4096};}
fn missing_node()->Node {return Node{kind:0,name:[],children:[],min:0,max:0,comma:false,range:[]};}
fn node(graph:Graph,index:u32)->Node {return graph.nodes.at_or(index,missing_node());}
fn task(kind:u32,node:u32,start:u32)->Task {return Task{kind:kind,node:node,remaining:[],count:0,start:start};}
fn evaluations(children:List<u32>)->List<Task> {return children.map(fn(child)=>task(0,child,0));}
fn valid_node(graph:Graph,item:Node)->Bool {
    let size=length(item.children);
    return item.kind>=1 && item.kind<=12 && components.units(item.name) && components.units(item.range) && (item.kind>5 || length(item.name)>0) &&
        foldl(item.children,true,fn(index)=>fn(ok)=>ok && index<length(graph.nodes)) &&
        (item.kind>5 || size==0) && (item.kind<10 || size==1) &&
        (item.kind!=10 || item.max>=item.min) && (item.kind!=7 && item.kind!=8 && item.kind!=9 || size>0);
}
fn valid_limits(limits:Limits)->Bool {return limits.nodes>0 && limits.nodes<=65535 && limits.tokens>0 && limits.tokens<=65535 && limits.steps>0 && limits.paths>0 && limits.paths<=65535 && limits.depth>0 && limits.depth<=65535 && limits.captures>0 && limits.captures<=1048576 && limits.repetitions>0 && limits.repetitions<=65535;}
fn valid_graph(graph:Graph,limits:Limits)->Bool {return length(graph.nodes)>0 && length(graph.nodes)<=limits.nodes && graph.root<length(graph.nodes) && foldl(graph.nodes,true,fn(item)=>fn(ok)=>ok && valid_node(graph,item));}
fn closing_token(kind:u32)->components.Token {
    return components.Token{kind:kind,raw:[if kind==20 {93} else {if kind==22 {41} else {125}}],value:[],number:[],flags:0};
}
fn eof_closers(values:parser.Values)->List<components.Token> {
    let count=length(values.source.tokens);
    return foldl(components.range(count),[],fn(offset)=>fn(result)=>append_closer(values,count-offset-1,result));
}
fn append_closer(values:parser.Values,index:u32,result:List<components.Token>)->List<components.Token> {
    let closing=components.closing(parser.token(values,index).kind);
    return if closing>0 && values.mates.at_or(index,parser.missing())==parser.missing() {result.concat([closing_token(closing)])} else {result};
}
fn indexed_input(tokens:List<components.Token>,source:List<u32>,indexed:components.Indexed)->Input {
    return Input{tokens:tokens,source:source,after:components.range(length(tokens)).map(fn(index)=>if components.closing(tokens.at_or(index,components.empty_token()).kind)>0 {indexed.mates.at_or(index,index)+1} else {index+1})};
}
fn input(values:parser.Values,limits:Limits)->Result<Input,Failure> {
    let roots=parser.non_whitespace(values,components.range(length(values.source.tokens)));
    let closers=eof_closers(values);let tokens=roots.map(fn(index)=>parser.token(values,index)).concat(closers);
    if length(tokens)>limits.tokens {return Err(Failure.Budget);}
    let source=roots.concat(closers.map(fn(item)=>parser.missing()));
    return components.index(tokens).fold(fn(indexed)=>Ok(indexed_input(tokens,source,indexed)),fn(error)=>Err(Failure.InvalidInput));
}
fn valid_input(input:Input,limits:Limits)->Bool {
    let count=length(input.tokens);
    return count<=limits.tokens && length(input.after)==count && length(input.source)==count &&
        foldl(components.range(count),true,fn(index)=>fn(ok)=>ok && input.after.at_or(index,0)>index && input.after.at_or(index,unbounded())<=count);
}
fn begin(graph:Graph,input:Input,limits:Limits)->Machine {
    let error:Option<Failure>=if !valid_limits(limits) || !valid_graph(graph,limits) {Some(Failure.InvalidGrammar)} else {if !valid_input(input,limits) {Some(Failure.InvalidInput)} else {None}};
    return Machine{graph:graph,input:input,limits:limits,remaining:limits.steps,branches:[Branch{cursor:0,tasks:[task(0,graph.root,0)],captures:[]}],pending:None,result:None,failure:error,unsupported:false};
}
fn done(state:Machine)->Bool {return state.result!=None || state.failure!=None;}
fn failed(state:Machine,error:Failure)->Machine {return Machine{..state,failure:Some(error)};}
fn enqueue(state:Machine,branches:List<Branch>)->Machine {
    if length(branches)+length(state.branches)>state.limits.paths || !foldl(branches,true,fn(branch)=>fn(ok)=>ok && length(branch.tasks)<=state.limits.depth && length(branch.captures)<=state.limits.captures) {return failed(state,Failure.Budget);}
    return Machine{..state,branches:branches.concat(state.branches)};
}
fn proceed(state:Machine,branch:Branch,tasks:List<Task>)->Machine {return enqueue(state,[Branch{..branch,tasks:tasks.concat(branch.tasks)}]);}
fn literal(token:components.Token,value:List<u32>)->Bool {
    if token.kind==9 {return token.value==value;}
    if token.kind==16 {return value==[58];}
    if token.kind==17 {return value==[59];}
    if token.kind==18 {return value==[44];}
    if token.kind==19 {return value==[91];}
    if token.kind==20 {return value==[93];}
    if token.kind==21 {return value==[40];}
    if token.kind==22 {return value==[41];}
    if token.kind==23 {return value==[123];}
    return token.kind==24 && value==[125];
}
fn terminal(state:Machine,branch:Branch,item:Node)->Machine {
    if branch.cursor>=length(state.input.tokens) {return state;}
    let token=state.input.tokens.at_or(branch.cursor,components.empty_token());
    let ok=if item.kind==4 {literal(token,item.name)} else {token.kind==if item.kind==1 {1} else {if item.kind==2 {3} else {2}} && components.lower(token.value)==components.lower(item.name)};
    return if ok {enqueue(state,[Branch{..branch,cursor:branch.cursor+1}])} else {state};
}
fn alternatives(state:Machine,branch:Branch,children:List<u32>)->Machine {return enqueue(state,children.map(fn(child)=>Branch{..branch,tasks:[task(0,child,0)].concat(branch.tasks)}));}
fn evaluate(state:Machine,branch:Branch,index:u32)->Machine {
    let item=node(state.graph,index);let ready=Branch{..branch,tasks:[task(14,index,branch.cursor)].concat(branch.tasks)};
    if item.kind<=4 {return terminal(state,ready,item);}
    if item.kind==5 {return Machine{..state,pending:Some(Request{node:index,cursor:branch.cursor,branch:ready})};}
    if item.kind==6 {return proceed(state,ready,evaluations(item.children));}
    if item.kind==7 {return alternatives(state,ready,item.children);}
    if item.kind==8 || item.kind==9 {return proceed(state,ready,[Task{kind:if item.kind==8 {1} else {2},node:index,remaining:item.children,count:0,start:branch.cursor}]);}
    if item.kind==10 {return proceed(state,ready,[task(3,index,branch.cursor)]);}
    if item.kind==11 {return proceed(state,ready,[task(0,item.children.at_or(0,0),0),task(5,index,branch.cursor)]);}
    return proceed(state,ready,evaluations(item.children));
}
fn shuffle_branch(branch:Branch,current:Task,index:u32)->Branch {
    let rest=current.remaining.take(index).concat(current.remaining.drop(index+1));
    let next=Task{..current,remaining:rest,count:current.count+1};
    return Branch{..branch,tasks:[task(0,current.remaining.at_or(index,0),0),next].concat(branch.tasks)};
}
fn shuffle(state:Machine,branch:Branch,current:Task)->Machine {
    let stop=length(current.remaining)==0 || current.kind==2 && current.count>0;
    let branches=components.range(length(current.remaining)).map(fn(index)=>shuffle_branch(branch,current,index));
    return enqueue(state,(if stop {[branch]} else {[]}).concat(branches));
}
fn repetition_branch(branch:Branch,current:Task,item:Node,limits:Limits)->Branch {
    let guard=Task{..current,kind:4,count:current.count+1,start:branch.cursor};
    let tasks=[task(0,item.children.at_or(0,0),0),guard].concat(branch.tasks);
    let repeated=if item.comma && current.count>0 {[task(6,current.node,0)].concat(tasks)} else {tasks};
    return Branch{..branch,tasks:if current.count>=limits.repetitions {[task(15,current.node,0)].concat(repeated)} else {repeated}};
}
fn repetition(state:Machine,branch:Branch,current:Task)->Machine {
    let item=node(state.graph,current.node);let stop=current.count>=item.min;
    let branches=if current.count<item.max {[repetition_branch(branch,current,item,state.limits)]} else {[]};
    return enqueue(state,(if stop {[branch]} else {[]}).concat(branches));
}
fn repeated(state:Machine,branch:Branch,current:Task)->Machine {
    let item=node(state.graph,current.node);
    // For comma lists every item must consume a value, not just a separator.
    let first=if item.comma && current.count>1 {current.start+1} else {current.start};
    if item.comma && branch.cursor<=first {return state;}
    // An unbounded nullable term cannot generate an infinite epsilon loop.
    // Preserve enough empty occurrences to meet min; consuming alternatives
    // are independent branches and remain available to the whole-value match.
    if branch.cursor==current.start && item.max==unbounded() && current.count>=item.min {return enqueue(state,[branch]);}
    return proceed(state,branch,[Task{..current,kind:3}]);
}
fn capture(state:Machine,branch:Branch,current:Task)->Machine {
    if length(branch.captures)>=state.limits.captures {return failed(state,Failure.Budget);}
    return enqueue(state,[Branch{..branch,captures:branch.captures.concat([Capture{node:current.node,start:current.start,end:branch.cursor}])}]);
}
fn execute(state:Machine,branch:Branch,current:Task)->Machine {
    if current.kind==15 {return failed(state,Failure.Budget);}
    if current.kind==0 {return evaluate(state,branch,current.node);}
    if current.kind==1 || current.kind==2 {return shuffle(state,branch,current);}
    if current.kind==3 {return repetition(state,branch,current);}
    if current.kind==4 {return repeated(state,branch,current);}
    if current.kind==5 {return if branch.cursor>current.start {enqueue(state,[branch])} else {state};}
    if current.kind==6 {return if literal(state.input.tokens.at_or(branch.cursor,components.empty_token()),[44]) {enqueue(state,[Branch{..branch,cursor:branch.cursor+1}])} else {state};}
    return capture(state,branch,current);
}
fn step(state:Machine)->Machine {
    if done(state) || state.pending!=None {return state;}
    if state.remaining==0 {return failed(state,Failure.Budget);}
    if length(state.branches)==0 {return if state.unsupported {failed(state,Failure.Unsupported)} else {Machine{..state,result:Some(Match{matched:false,captures:[]})}};}
    let branch=state.branches.at_or(0,Branch{cursor:0,tasks:[],captures:[]});let rest=Machine{..state,remaining:state.remaining-1,branches:state.branches.drop(1)};
    if length(branch.tasks)==0 {return if branch.cursor==length(state.input.tokens) {Machine{..rest,result:Some(Match{matched:true,captures:branch.captures})}} else {rest};}
    return execute(rest,Branch{..branch,tasks:branch.tasks.drop(1)},branch.tasks.at_or(0,task(0,0,0)));
}
fn resolve_request(state:Machine,request:Request,ends:List<u32>,unsupported:Bool)->Machine {
    if state.remaining==0 {return failed(state,Failure.Budget);}
    if !foldl(ends,true,fn(end)=>fn(ok)=>ok && valid_end(request.cursor,end,length(state.input.tokens))) {return failed(state,Failure.InvalidResolution);}
    let unique:List<u32>=foldl(ends,[],fn(end)=>fn(result)=>unique_end(result,end));
    return enqueue(Machine{..state,remaining:state.remaining-1,pending:None,unsupported:state.unsupported || unsupported},unique.map(fn(end)=>Branch{..request.branch,cursor:end}));
}
fn valid_end(cursor:u32,end:u32,count:u32)->Bool {return end>=cursor && end<=count;}
fn unique_end(ends:List<u32>,end:u32)->List<u32> {return if foldl(ends,false,fn(before)=>fn(found)=>found || before==end) {ends} else {ends.concat([end])};}
fn resolve(state:Machine,ends:List<u32>,unsupported:Bool)->Machine {
    if done(state) {return state;}
    return state.pending.fold(fn(request)=>resolve_request(state,request,ends,unsupported),fn(unit)=>failed(state,Failure.InvalidResolution));
}
fn output(state:Machine)->Result<Match,Failure> {return state.failure.fold(fn(error)=>Err(error),fn(unit)=>state.result.fold(fn(result)=>Ok(result),fn(unit)=>Err(Failure.InvalidResolution)));}
