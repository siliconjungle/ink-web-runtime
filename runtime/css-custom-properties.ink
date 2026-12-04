module Ink.Web.CSSCustomProperties;
import "css-components.ink" as components;
import "css-cascade.ink" as cascade;
import "css-selectors.ink" as selectors;
import "text.ink" as text;

// Unregistered custom properties, supplied as already matched declarations.
// Current argument grammar and literal-name argument grammar are explicit
// profiles. The latter performs the older parse-time var-name eligibility test.
// Substitution is a bounded ordinary state machine; no target/library shortcut.
record Value { valid:Bool, tokens:List<components.Token>, }
record Binding { name:List<u32>, value:Value, }
record Environment { schema:u32, bindings:List<Binding>, }
record Declaration { tokens:List<components.Token>, weight:cascade.Weight, rule:u32, source:u32, animation_tainted:Bool, }
record Property { name:List<u32>, declarations:List<Declaration>, }
record Limits { steps:u32, work:u64, tokens:u32, frames:u32, }
record Profile { literal_names:Bool, halt_cyclic:Bool, brace_arguments:Bool, }
enum Failure { InvalidInput, InvalidState, Budget, Unsupported, }
record Memo { status:u32, value:Value, }
record Selection { remaining:List<Declaration>, fixed:Bool, value:Value, done:Bool, }
record Frame {
    kind:u32, input:components.Indexed, cursor:u32, output:Value,
    owner:Option<u32>, guard:Option<u32>, remaining:List<Declaration>,
    fallback:List<components.Token>, has_fallback:Bool,
    open:components.Token, close:components.Token,
}
record Machine {
    schema:u32, properties:List<Property>, parent:Environment,
    memo:List<Memo>, cyclic:List<Bool>, active:List<u32>, frames:List<Frame>,
    reply:Option<Value>, next:u32, steps:u32, work:u64,
    limits:Limits, profile:Profile, failure:Option<Failure>,
}
record Inserting { values:List<Declaration>, inserted:Bool, }

fn current_profile()->Profile {return Profile{literal_names:false,halt_cyclic:true,brace_arguments:true};}
fn legacy_profile()->Profile {return Profile{literal_names:true,halt_cyclic:false,brace_arguments:false};}
fn invalid()->Value {return Value{valid:false,tokens:[]};}
fn empty_environment()->Environment {return Environment{schema:1,bindings:[]};}
fn default_limits()->Limits {return Limits{steps:1000000,work:50000000,tokens:65535,frames:4096};}
fn empty_declaration()->Declaration {return Declaration{tokens:[],weight:cascade.default_weight(),rule:0,source:0,animation_tainted:false};}
fn empty_frame()->Frame {return Frame{kind:0,input:components.Indexed{tokens:[],mates:[]},cursor:0,output:Value{valid:true,tokens:[]},owner:None,guard:None,remaining:[],fallback:[],has_fallback:false,open:components.empty_token(),close:components.empty_token()};}
fn top(state:Machine)->Frame {return state.frames.at_or(length(state.frames)-1,empty_frame());}
fn set_top(state:Machine,frame:Frame)->Machine {return Machine{..state,frames:buffer(state.frames).set(length(state.frames)-1,frame).freeze()};}
fn fail(state:Machine,error:Failure)->Machine {return Machine{..state,failure:Some(error)};}
fn charge(state:Machine,cost:u64)->Machine {return if cost>state.work {fail(state,Failure.Budget)} else {Machine{..state,work:state.work-cost}};}
fn done(state:Machine)->Bool {return state.failure!=None || state.next>=length(state.properties) && length(state.frames)==0;}
fn lookup(environment:Environment,name:List<u32>)->Value {
    return foldl(environment.bindings,invalid(),fn(binding)=>fn(found)=>if binding.name==name {binding.value} else {found});
}
fn property_index(properties:List<Property>,name:List<u32>)->Option<u32> {
    return foldl(components.range(length(properties)),None,fn(index)=>fn(found)=>if properties.at_or(index,Property{name:[],declarations:[]}).name==name {Some(index)} else {found});
}
fn insert(values:List<Declaration>,item:Declaration)->List<Declaration> {
    let result=foldl(values,Inserting{values:[],inserted:false},fn(current)=>fn(result)=>
        if !result.inserted && cascade.greater(item.weight,current.weight) {Inserting{values:result.values.concat([item,current]),inserted:true}}
        else {Inserting{..result,values:result.values.concat([current])}});
    return if result.inserted {result.values} else {result.values.concat([item])};
}
fn prepare(property:Property,literal_names:Bool)->Property {
    return Property{..property,declarations:foldl(property.declarations,[],fn(item)=>fn(result)=>
        prepare_item(result,item,literal_names))};
}
fn prepare_item(result:List<Declaration>,item:Declaration,literal_names:Bool)->List<Declaration> {
    return if components.declaration(item.tokens,literal_names) {insert(result,Declaration{..item,tokens:components.trim(item.tokens)})} else {result};
}
fn tier(weight:cascade.Weight)->cascade.Weight {return cascade.Weight{..weight,specificity:selectors.zero(),scope:None,order:0};}
fn earlier_origin(candidate:cascade.Origin,origin:cascade.Origin)->Bool {
    return if origin==cascade.Origin.UserAgent {false} else {if origin==cascade.Origin.User {candidate==cascade.Origin.UserAgent} else {candidate==cascade.Origin.User || candidate==cascade.Origin.UserAgent}};
}
fn keep_after_rollback(candidate:Declaration,selected:Declaration,keyword:u32)->Bool {
    if keyword==4 {return earlier_origin(candidate.weight.origin,selected.weight.origin);}
    if keyword==6 && selected.weight.origin!=cascade.Origin.Animation {
        return candidate.rule!=selected.rule || candidate.weight.origin!=selected.weight.origin || candidate.weight.context!=selected.weight.context || candidate.weight.attached!=selected.weight.attached;
    }
    if selected.weight.attached && selected.weight.important {
        return !candidate.weight.attached && candidate.weight.origin!=cascade.Origin.Animation;
    }
    return cascade.greater(tier(cascade.Weight{..selected.weight,important:false}),tier(candidate.weight));
}
fn rollback(remaining:List<Declaration>,keyword:u32)->List<Declaration> {
    let selected=remaining.at_or(0,empty_declaration());
    return foldl(remaining,[],fn(candidate)=>fn(result)=>if keep_after_rollback(candidate,selected,keyword) {result.concat([candidate])} else {result});
}
fn select_step(parent:Value,selection:Selection)->Selection {
    if length(selection.remaining)==0 {return Selection{..selection,fixed:true,value:parent,done:true};}
    let selected=selection.remaining.at_or(0,empty_declaration());let keyword=components.keyword(selected.tokens);
    if keyword==0 {return Selection{..selection,done:true};}
    if keyword==1 {return Selection{..selection,fixed:true,value:invalid(),done:true};}
    if keyword==2 || keyword==3 {return Selection{..selection,fixed:true,value:parent,done:true};}
    return Selection{..selection,remaining:rollback(selection.remaining,keyword)};
}
fn select(remaining:List<Declaration>,parent:Value)->Selection {
    return repeat_until(length(remaining)+1,Selection{remaining:remaining,fixed:false,value:invalid(),done:false},fn(selection)=>selection.done,fn(index)=>fn(selection)=>select_step(parent,selection));
}
fn memo_value(state:Machine,index:u32,value:Value)->Machine {
    return Machine{..state,memo:buffer(state.memo).set(index,Memo{status:2,value:value}).freeze(),reply:Some(value)};
}
fn push(state:Machine,frame:Frame)->Machine {
    return if length(state.frames)>=state.limits.frames {fail(state,Failure.Budget)} else {Machine{..state,frames:state.frames.concat([frame])}};
}
fn push_stream(state:Machine,tokens:List<components.Token>,owner:Option<u32>,remaining:List<Declaration>)->Machine {
    return push_stream_guard(state,tokens,owner,owner,remaining);
}
fn push_stream_guard(state:Machine,tokens:List<components.Token>,owner:Option<u32>,guard:Option<u32>,remaining:List<Declaration>)->Machine {
    if length(tokens)>state.limits.tokens {return fail(state,Failure.Budget);}
    let cost=word_widen_u32_to_u64(length(tokens));let charged=charge(state,cost+cost+word_widen_u32_to_u64(1));
    if charged.failure!=None {return charged;}
    return components.index(tokens).fold(fn(input)=>push(charged,Frame{..empty_frame(),input:input,owner:owner,guard:guard,remaining:remaining}),fn(error)=>fail(charged,Failure.InvalidState));
}
fn start_selected(state:Machine,index:u32,selection:Selection)->Machine {
    if !selection.done {return fail(state,Failure.InvalidState);}
    if selection.fixed {return memo_value(state,index,selection.value);}
    let marked=Machine{..state,memo:buffer(state.memo).set(index,Memo{status:1,value:invalid()}).freeze(),active:state.active.concat([index])};
    return push_stream(marked,selection.remaining.at_or(0,empty_declaration()).tokens,Some(index),selection.remaining);
}
fn cycle(state:Machine,index:u32)->Machine {
    let start:Option<u32>=foldl(components.range(length(state.active)),None,fn(at)=>fn(found)=>if state.active.at_or(at,4294967295)==index {Some(at)} else {found});
    return start.fold(fn(start)=>Machine{..state,cyclic:foldl(state.active.drop(start),state.cyclic,fn(at)=>fn(cyclic)=>buffer(cyclic).set(at,true).freeze()),reply:Some(invalid())},fn(unit)=>fail(state,Failure.InvalidState));
}
fn start_property(state:Machine,index:u32)->Machine {
    let memo=state.memo.at_or(index,Memo{status:3,value:invalid()});
    if memo.status==2 {return Machine{..state,reply:Some(memo.value)};}
    if memo.status==1 {return cycle(state,index);}
    if memo.status!=0 {return fail(state,Failure.InvalidState);}
    let property=state.properties.at_or(index,Property{name:[],declarations:[]});
    return start_selected(state,index,select(property.declarations,lookup(state.parent,property.name)));
}
fn complete(state:Machine,value:Value)->Machine {return Machine{..state,frames:state.frames.take(length(state.frames)-1),reply:Some(value)};}
fn finish_property(state:Machine,index:u32,value:Value)->Machine {
    if state.active.at_or(length(state.active)-1,4294967295)!=index {return fail(state,Failure.InvalidState);}
    return memo_value(Machine{..state,frames:state.frames.take(length(state.frames)-1),active:state.active.take(length(state.active)-1)},index,value);
}
fn finish_selected(state:Machine,index:u32,selection:Selection)->Machine {
    if !selection.done {return fail(state,Failure.InvalidState);}
    if selection.fixed {return finish_property(state,index,selection.value);}
    return push_stream(Machine{..state,frames:state.frames.take(length(state.frames)-1)},selection.remaining.at_or(0,empty_declaration()).tokens,Some(index),selection.remaining);
}
fn finish_stream(state:Machine,frame:Frame)->Machine {
    return frame.owner.fold(fn(index)=>finish_owned(state,frame,index),fn(unit)=>complete(state,frame.output));
}
fn finish_owned(state:Machine,frame:Frame,index:u32)->Machine {
    if state.cyclic.at_or(index,true) || !frame.output.valid {return finish_property(state,index,invalid());}
    let keyword=components.keyword(frame.output.tokens);
    if keyword==0 {return finish_property(state,index,frame.output);}
    let parent=lookup(state.parent,state.properties.at_or(index,Property{name:[],declarations:[]}).name);
    return if keyword==1 {finish_property(state,index,invalid())} else {if keyword==2 || keyword==3 {finish_property(state,index,parent)} else {finish_selected(state,index,select(rollback(frame.remaining,keyword),parent))}};
}
fn append(state:Machine,frame:Frame,value:Value)->Machine {
    if !frame.output.valid || !value.valid {return set_top(state,Frame{..frame,output:invalid()});}
    if length(value.tokens)>state.limits.tokens || length(frame.output.tokens)>state.limits.tokens-length(value.tokens) {return fail(state,Failure.Budget);}
    let charged=charge(state,word_widen_u32_to_u64(length(value.tokens))+word_widen_u32_to_u64(1));
    return if charged.failure!=None {charged} else {set_top(charged,Frame{..frame,output:Value{valid:true,tokens:frame.output.tokens.concat(value.tokens)}})};
}
fn unsupported(token:components.Token)->Bool {
    let name=components.lower(token.value);
    return token.kind==12 && token.value.take(2)==[45,45] || token.kind==2 &&
        (components.custom_name(token.value) || name==text.code_units("env") || name==text.code_units("attr") || name==text.code_units("if") || name==text.code_units("inherit") || name==text.code_units("first-valid") || name==text.code_units("ident") || name==text.code_units("random") || name==text.code_units("random-item"));
}
fn spread(input:components.Indexed,cursor:u32)->Bool {
    return input.tokens.at_or(cursor,components.empty_token()).kind==9 && input.tokens.at_or(cursor,components.empty_token()).value==[46] &&
        input.tokens.at_or(cursor+1,components.empty_token()).kind==9 && input.tokens.at_or(cursor+1,components.empty_token()).value==[46] &&
        input.tokens.at_or(cursor+2,components.empty_token()).kind==9 && input.tokens.at_or(cursor+2,components.empty_token()).value==[46] &&
        input.tokens.at_or(cursor+3,components.empty_token()).kind==2;
}
fn start_var(state:Machine,inner:List<components.Token>)->Machine {
    let args=components.arguments(inner);
    if !args.valid {return Machine{..state,reply:Some(invalid())};}
    let first=if state.profile.brace_arguments {components.unwrap(args.first)} else {args.first};
    let fallback=if state.profile.brace_arguments {components.unwrap(args.fallback)} else {args.fallback};
    let waiting=push(state,Frame{..empty_frame(),kind:1,fallback:fallback,has_fallback:args.has_fallback});
    return push_stream(waiting,first,None,[]);
}
fn start_block(state:Machine,token:components.Token,close:components.Token,inner:List<components.Token>,guard:Option<u32>)->Machine {
    return push_stream_guard(push(state,Frame{..empty_frame(),kind:4,open:token,close:close}),inner,None,guard,[]);
}
fn stream_token(state:Machine,frame:Frame)->Machine {
    let token=frame.input.tokens.at_or(frame.cursor,components.empty_token());
    if unsupported(token) || spread(frame.input,frame.cursor) {return fail(state,Failure.Unsupported);}
    if components.closing(token.kind)>0 {
        let end=frame.input.mates.at_or(frame.cursor,4294967295);
        if end>=length(frame.input.tokens) || end<=frame.cursor {return fail(state,Failure.InvalidState);}
        let moved=set_top(state,Frame{..frame,cursor:end+1});let inner=frame.input.tokens.drop(frame.cursor+1).take(end-frame.cursor-1);
        return if token.kind==2 && components.lower(token.value)==text.code_units("var") {start_var(moved,inner)} else {start_block(moved,token,frame.input.tokens.at_or(end,components.empty_token()),inner,frame.guard)};
    }
    return append(state,Frame{..frame,cursor:frame.cursor+1},Value{valid:true,tokens:[token]});
}
fn stream(state:Machine,frame:Frame)->Machine {
    if state.profile.halt_cyclic && frame.guard.fold(fn(index)=>state.cyclic.at_or(index,true),fn(unit)=>false) {return finish_stream(state,Frame{..frame,output:invalid()});}
    if state.reply!=None {return state.reply.fold(fn(value)=>append(Machine{..state,reply:None},frame,value),fn(unit)=>fail(state,Failure.InvalidState));}
    return if frame.cursor>=length(frame.input.tokens) {finish_stream(state,frame)} else {stream_token(state,frame)};
}
fn missing_var(state:Machine,frame:Frame)->Machine {
    if !frame.has_fallback {return complete(state,invalid());}
    return push_stream(set_top(state,Frame{..frame,kind:3}),frame.fallback,None,[]);
}
fn named_var(state:Machine,frame:Frame,value:Value)->Machine {
    if !value.valid {return missing_var(state,frame);}
    return components.name(value.tokens).fold(fn(name)=>named_lookup(state,frame,name),fn(unit)=>missing_var(state,frame));
}
fn named_lookup(state:Machine,frame:Frame,name:List<u32>)->Machine {
    let waiting=set_top(state,Frame{..frame,kind:2});
    return property_index(state.properties,name).fold(fn(index)=>start_property(waiting,index),fn(unit)=>Machine{..waiting,reply:Some(lookup(state.parent,name))});
}
fn wait_value(state:Machine,frame:Frame,value:Value)->Machine {return if value.valid {complete(state,value)} else {missing_var(state,frame)};}
fn wait_block(state:Machine,frame:Frame,value:Value)->Machine {
    if !value.valid {return complete(state,invalid());}
    if length(value.tokens)>state.limits.tokens-2 {return fail(state,Failure.Budget);}
    return complete(state,Value{valid:true,tokens:[frame.open].concat(value.tokens).concat([frame.close])});
}
fn waiting(state:Machine,frame:Frame,value:Value)->Machine {
    let cleared=Machine{..state,reply:None};
    return if frame.kind==1 {named_var(cleared,frame,value)} else {if frame.kind==2 {wait_value(cleared,frame,value)} else {if frame.kind==3 {complete(cleared,value)} else {if frame.kind==4 {wait_block(cleared,frame,value)} else {fail(cleared,Failure.InvalidState)}}}};
}
fn step(state:Machine)->Machine {
    if state.schema!=1 {return fail(state,Failure.InvalidState);}
    if done(state) {return state;}
    if state.steps==0 {return fail(state,Failure.Budget);}
    let charged=charge(Machine{..state,steps:state.steps-1},1);
    if charged.failure!=None {return charged;}
    if length(charged.frames)==0 {return start_property(Machine{..charged,next:charged.next+1,reply:None},charged.next);}
    let frame=top(charged);
    return if frame.kind==0 {stream(charged,frame)} else {charged.reply.fold(fn(value)=>waiting(charged,frame,value),fn(unit)=>fail(charged,Failure.InvalidState))};
}
fn input_cost(properties:List<Property>,parent:Environment)->u64 {
    return foldl(properties,word_widen_u32_to_u64(length(properties))*word_widen_u32_to_u64(length(properties)),fn(property)=>fn(total)=>
        total+word_widen_u32_to_u64(length(property.declarations))*word_widen_u32_to_u64(length(property.declarations))+
        foldl(property.declarations,word_widen_u32_to_u64(0),fn(item)=>fn(cost)=>cost+word_widen_u32_to_u64(length(item.tokens))*word_widen_u32_to_u64(length(item.tokens))))+
        foldl(parent.bindings,word_widen_u32_to_u64(length(parent.bindings))*word_widen_u32_to_u64(length(parent.bindings)),fn(binding)=>fn(total)=>total+word_widen_u32_to_u64(length(binding.value.tokens))*word_widen_u32_to_u64(length(binding.value.tokens)));
}
fn known_computed(value:Value,limits:Limits)->Bool {
    return length(value.tokens)<=limits.tokens && if !value.valid {length(value.tokens)==0} else {
        components.declaration(value.tokens,false) && components.keyword(value.tokens)==0 &&
        foldl(value.tokens,true,fn(token)=>fn(valid)=>valid && !unsupported(token) && !(token.kind==2 && components.lower(token.value)==text.code_units("var")))
    };
}
fn properties_valid(properties:List<Property>,limits:Limits)->Bool {
    return foldl(components.range(length(properties)),true,fn(index)=>fn(valid)=>valid && property_valid(properties,index,limits));
}
fn property_valid(properties:List<Property>,index:u32,limits:Limits)->Bool {
    let property=properties.at_or(index,Property{name:[],declarations:[]});
    return components.custom_name(property.name) && !foldl(properties.take(index),false,fn(previous)=>fn(found)=>found || previous.name==property.name) &&
        foldl(property.declarations,true,fn(item)=>fn(valid)=>valid && length(item.tokens)<=limits.tokens &&
            cascade.valid(cascade.Declaration{property:property.name,value:[],weight:item.weight,source:item.source}));
}
fn parent_valid(parent:Environment,limits:Limits)->Bool {
    return parent.schema==1 && foldl(components.range(length(parent.bindings)),true,fn(index)=>fn(valid)=>valid && parent_binding_valid(parent,index,limits));
}
fn parent_binding_valid(parent:Environment,index:u32,limits:Limits)->Bool {
    let binding=parent.bindings.at_or(index,Binding{name:[],value:invalid()});
    return components.custom_name(binding.name) && known_computed(binding.value,limits) && !foldl(parent.bindings.take(index),false,fn(previous)=>fn(found)=>found || previous.name==binding.name);
}
fn begin(properties:List<Property>,parent:Environment,profile:Profile,limits:Limits)->Result<Machine,Failure> {
    if limits.tokens<2 || limits.tokens>65535 || limits.frames==0 || limits.frames>65535 || limits.steps==0 {return Err(Failure.InvalidInput);}
    if length(properties)>2048 || length(parent.bindings)>2048 {return Err(Failure.Budget);}
    if foldl(properties,word_widen_u32_to_u64(0),fn(property)=>fn(count)=>count+word_widen_u32_to_u64(length(property.declarations)))>65535 {return Err(Failure.Budget);}
    if !foldl(properties,true,fn(property)=>fn(valid)=>valid && foldl(property.declarations,true,fn(item)=>fn(valid)=>valid && length(item.tokens)<=limits.tokens)) ||
        !foldl(parent.bindings,true,fn(binding)=>fn(valid)=>valid && length(binding.value.tokens)<=limits.tokens) {return Err(Failure.Budget);}
    if !properties_valid(properties,limits) || !parent_valid(parent,limits) {return Err(Failure.InvalidInput);}
    let cost=input_cost(properties,parent);
    if cost>limits.work {return Err(Failure.Budget);}
    if foldl(properties,false,fn(property)=>fn(found)=>found || foldl(property.declarations,false,fn(item)=>fn(found)=>found || item.animation_tainted || item.weight.origin==cascade.Origin.Animation || item.weight.origin==cascade.Origin.Transition)) {return Err(Failure.Unsupported);}
    return Ok(Machine{schema:1,properties:properties.map(fn(property)=>prepare(property,profile.literal_names)),parent:parent,
        memo:properties.map(fn(property)=>Memo{status:0,value:invalid()}),cyclic:properties.map(fn(property)=>false),active:[],frames:[],reply:None,next:0,steps:limits.steps,work:limits.work-cost,limits:limits,profile:profile,failure:None});
}
fn run_steps(state:Machine,steps:u32)->Machine {return repeat_until(steps,state,fn(state)=>done(state),fn(index)=>fn(state)=>step(state));}
fn run(state:Machine)->Machine {let result=run_steps(state,state.steps);return if done(result) {result} else {fail(result,Failure.Budget)};}
fn computed_environment(state:Machine)->Environment {
    let inherited:List<Binding>=foldl(state.parent.bindings,[],fn(binding)=>fn(result)=>if property_index(state.properties,binding.name)==None {result.concat([binding])} else {result});
    return Environment{schema:1,bindings:inherited.concat(components.range(length(state.properties)).map(fn(index)=>Binding{
        name:state.properties.at_or(index,Property{name:[],declarations:[]}).name,value:state.memo.at_or(index,Memo{status:3,value:invalid()}).value}))};
}
fn environment(state:Machine)->Result<Environment,Failure> {
    return state.failure.fold(fn(error)=>Err(error),fn(unit)=>if !done(state) || length(state.active)!=0 {Err(Failure.InvalidState)} else {Ok(computed_environment(state))});
}
fn evaluate(properties:List<Property>,parent:Environment,profile:Profile,limits:Limits)->Result<Environment,Failure> {
    return begin(properties,parent,profile,limits).fold(fn(state)=>environment(run(state)),fn(error)=>Err(error));
}
