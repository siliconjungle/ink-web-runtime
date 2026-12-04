module Ink.Web.Machine;
import "value.ink" as v;
import "completion.ink" as c;
import "environment.ink" as e;
import "heap.ink" as h;
import "operations.ink" as operations;
import "work.ink" as w;
import "number.ink" as number;
import "array.ink" as array;
import "integer-text.ink" as integer_text;
import "class.ink" as classes;
import "receiver.ink" as receivers;
import "equality.ink" as equality;
import "relational.ink" as relational;
import "namespace.ink" as namespaces;
import "descriptor.ink" as descriptors;
import "object.ink" as object_ops;
import "intrinsics.ink" as intrinsics;
import "aggregate.ink" as aggregates;
import "call-list.ink" as call_list;
import "bound.ink" as bound_functions;
import "symbol.ink" as symbols;
import "iterator.ink" as iterators;
import "iteration-record.ink" as iteration_records;
import "enumeration.ink" as enumeration;
import "arguments.ink" as arguments_objects;
import "control.ink" as control;
import "intrinsic-profile.ink" as profiles;
import "collection.ink" as collections;
import "keyed-collection.ink" as keyed;
import "grouping.ink" as grouping;
import "set-operation.ink" as set_operation;
import "weak-collection.ink" as weak_collections;

fn enumeration_record(state:State,reference:v.Value)->Result<enumeration.Cursor,c.Failure> {
    return h.identity(reference).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>
        object.enumeration.fold(fn(cursor)=>Ok(cursor),fn(unit)=>Err(c.Failure.InvalidState)),
        fn(error)=>Err(error)),fn(unit)=>Err(c.Failure.InvalidState));
}
fn enumeration_update(state:State,reference:v.Value,cursor:enumeration.Cursor)->State {
    return h.identity(reference).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>
        State{..state,objects:h.replace(state.objects,id,h.Object{..object,enumeration:Some(cursor)})},
        fn(error)=>fault(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn enumeration_again(state:State,reference:v.Value,cursor:enumeration.Cursor)->State {
    return schedule(enumeration_update(state,reference,cursor),[w.job(121,reference,v.Value.Undefined,0,0)]);
}
fn enumeration_keys(keys:List<h.Key>)->List<List<u32>> {
    let empty:Buffer<List<u32>>=buffer([]);
    return foldl(keys,empty,fn(key)=>fn(result)=>if namespaces.symbolic(key) {result} else {result.push(operations.text_value(object_ops.key_value(key)))}).freeze();
}
fn enumeration_found(state:State,reference:v.Value,cursor:enumeration.Cursor,key:List<u32>,item:h.Property)->State {
    let visited=enumeration.visit(cursor,key);
    return if item.enumerable {push(enumeration_update(state,reference,visited),v.Value.Text(key))} else {enumeration_again(state,reference,visited)};
}
fn enumeration_candidate(state:State,reference:v.Value,cursor:enumeration.Cursor,id:u64)->State {
    let key=cursor.keys.at_or(cursor.index,[]);
    let advanced=enumeration.advance(cursor);
    return if enumeration.seen(cursor,key) {enumeration_again(state,reference,advanced)} else {
        namespaces.own(state.objects,state.environments,v.Value.Object(id),h.Key.Text(key)).fold(fn(found)=>found.fold(
            fn(item)=>enumeration_found(state,reference,advanced,key,item),
            fn(unit)=>enumeration_again(state,reference,advanced)),fn(error)=>failure(state,error))
    };
}
fn enumeration_step(state:State,reference:v.Value)->State {
    return enumeration_record(state,reference).fold(fn(cursor)=>cursor.current.fold(fn(id)=>
        if !cursor.loaded {
            object_ops.enumeration_keys(state.objects,id).fold(fn(keys)=>
                enumeration_again(state,reference,enumeration.snapshot(cursor,enumeration_keys(keys))),
                fn(error)=>failure(state,error))
        } else {if cursor.index>=length(cursor.keys) {
            h.object(state.objects,id).fold(fn(object)=>enumeration_again(state,reference,enumeration.parent(cursor,object.prototype)),fn(error)=>fault(state,error))
        } else {enumeration_candidate(state,reference,cursor,id)}},fn(unit)=>push(state,v.Value.Undefined)),fn(error)=>fault(state,error));
}
fn enumeration_instruction(state:State,mode:u32)->State {
    let n=length(state.stack);
    if n==0 || mode>3 {return fault(state,c.Failure.InvalidState);}
    if mode==3 {return if n<2 {fault(state,c.Failure.InvalidState)} else {push(pop(state,2),top(state))};}
    let source=top(state);
    let next=pop(state,1);
    if mode==2 {return enumeration_record(state,source).fold(fn(cursor)=>push(next,v.Value.Boolean(cursor.current==None)),fn(error)=>fault(next,error));}
    if mode==1 {return enumeration_step(next,source);}
    // ToObject has no user conversion hooks. Null/undefined enumerate nothing.
    let boxed=if v.kind(source)<=1 || v.kind(source)==7 {next} else {native_value_of(next,source)};
    let current:Option<u64>=if v.kind(source)<=1 {None} else {h.identity(if v.kind(source)==7 {source} else {top(boxed)})};
    let ready=if v.kind(source)<=1 || v.kind(source)==7 {boxed} else {pop(boxed,1)};
    return allocated(ready,h.allocate(ready.objects,h.Object{..h.empty(),enumeration:Some(enumeration.start(current))}));
}

fn pattern_record(state:State,reference:v.Value)->Result<iteration_records.Record,c.Failure> {
    return h.identity(reference).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>
        object.iteration.fold(fn(record)=>Ok(record),fn(unit)=>Err(c.Failure.InvalidState)),
        fn(error)=>Err(error)),fn(unit)=>Err(c.Failure.InvalidState));
}
fn pattern_done(state:State,reference:v.Value,done:Bool)->State {
    return h.identity(reference).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>
        object.iteration.fold(fn(record)=>State{..state,objects:h.replace(state.objects,id,h.Object{..object,iteration:Some(iteration_records.completed(record,done))})},
        fn(unit)=>fault(state,c.Failure.InvalidState)),fn(error)=>fault(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn pattern_finished(state:State,mode:u32,target:v.Value)->State {
    return if mode==3 {state} else {push(state,if mode==4 {target} else {v.Value.Undefined})};
}
fn pattern_next(program:Program,state:State,reference:v.Value,mode:u32,target:v.Value)->State {
    return pattern_record(state,reference).fold(fn(record)=>if record.done {pattern_finished(state,mode,target)} else {
        // The private record cannot be observed by callbacks. Tentatively mark
        // done before next/done/value: any abrupt step leaves it completed.
        call_value(program,schedule(pattern_done(state,reference,true),[w.Job{..w.job(115,reference,v.Value.Undefined,0,mode),third:target}]),record.next,record.iterator,[])
    },fn(error)=>fault(state,error));
}
fn pattern_close(program:Program,state:State,reference:v.Value)->State {
    return pattern_record(state,reference).fold(fn(record)=>if record.done {state} else {
        read_resolved(program,schedule(pattern_done(state,reference,true),[w.job(119,record.iterator,v.Value.Undefined,0,0)]),record.iterator,h.Key.Text([114,101,116,117,114,110]))
    },fn(error)=>fault(state,error));
}
fn pattern_instruction(program:Program,state:State,mode:u32)->State {
    if length(state.stack)==0 || mode>7 {return fault(state,c.Failure.InvalidState);}
    if mode==7 {
        let n=length(state.stack);
        return if n<2 {fault(state,c.Failure.InvalidState)} else {
            pattern_close(program,schedule(pop(state,2),[w.job(59,top(state),v.Value.Undefined,0,0)]),state.stack.at_or(n-2,v.Value.Undefined))
        };
    }
    let source=top(state);
    let next=pop(state,1);
    if mode==6 {return pattern_record(state,source).fold(fn(record)=>push(next,v.Value.Boolean(record.done)),fn(error)=>fault(next,error));}
    if mode==1 {return read_resolved(program,schedule(next,[w.job(112,source,v.Value.Undefined,0,0)]),source,h.Key.Symbol(3));}
    if mode==5 {return pattern_close(program,next,source);}
    if mode==4 {
        let target=h.array(next.objects,0);
        return pattern_next(program,State{..next,objects:target.objects},source,mode,v.Value.Object(target.id));
    }
    return pattern_next(program,next,source,mode,v.Value.Undefined);
}
fn pattern_work(program:Program,state:State,job:w.Job)->State {
    if job.operation==118 {return pattern_next(program,state,job.left,4,job.third);}
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let value=top(state);
    let next=pop(state,1);
    if job.operation==112 {return call_value(program,schedule(next,[w.Job{..job,operation:113}]),value,job.left,[]);}
    if job.operation==113 {return if v.kind(value)!=7 {failure(next,c.Failure.Type)} else {
        read_resolved(program,schedule(next,[w.Job{..job,operation:114,left:value}]),value,h.Key.Text([110,101,120,116]))
    };}
    if job.operation==114 {return allocated(next,h.allocate(next.objects,h.Object{..h.empty(),iteration:Some(iteration_records.create(job.left,value))}));}
    if job.operation==115 {return if v.kind(value)!=7 {failure(next,c.Failure.Type)} else {
        read_resolved(program,schedule(next,[w.Job{..job,operation:116,arguments:[value]}]),value,h.Key.Text([100,111,110,101]))
    };}
    if job.operation==116 {
        if v.truthy(value) {return pattern_finished(next,job.b,job.third);}
        if job.b==3 {return pattern_done(next,job.left,false);}
        return read_resolved(program,schedule(next,[w.Job{..job,operation:117,arguments:[]}]),job.arguments.at_or(0,v.Value.Undefined),h.Key.Text([118,97,108,117,101]));
    }
    if job.operation==117 {
        let active=pattern_done(next,job.left,false);
        return if job.b==4 {array_append(schedule(active,[w.Job{..job,operation:118}]),job.third,value,false)} else {push(active,value)};
    }
    if job.operation==119 {return if v.kind(value)<=1 {next} else {
        call_value(program,schedule(next,[w.Job{..job,operation:120}]),value,job.left,[])
    };}
    return if v.kind(value)==7 {next} else {failure(next,c.Failure.Type)};
}

fn iterator_result(state:State,value:v.Value,done:Bool)->State {
    return allocated(state,h.allocate(state.objects,h.Object{..h.empty(),prototype:Some(0),properties:[
        h.property([118,97,108,117,101],value,true,true,true),h.property([100,111,110,101],v.Value.Boolean(done),true,true,true)]}));
}
fn iterator_allocate(state:State,source:v.Value,kind:u32)->State {
    return allocated(state,h.allocate(state.objects,h.Object{..h.empty(),prototype:Some(if kind==3 {state.iterator_prototypes.string} else {state.iterator_prototypes.array}),iterator:Some(iterators.cursor(kind,source))}));
}
fn iterator_native(program:Program,state:State,code:u32,receiver:v.Value)->State {
    if code==4294967227 {return push(state,receiver);}
    if code>=4294967229 && code<=4294967231 {return native_value_of(schedule(state,[w.job(107,v.Value.Undefined,v.Value.Undefined,4294967231-code,0)]),receiver);}
    if code==4294967225 {return if v.kind(receiver)<=1 {failure(state,c.Failure.Type)} else {string_conversion(program,schedule(state,[w.job(108,v.Value.Undefined,v.Value.Undefined,0,0)]),receiver)};}
    return h.identity(receiver).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>object.iterator.fold(fn(cursor)=>
        if (code==4294967226)!=(cursor.kind==3) {failure(state,c.Failure.Type)} else {
            if cursor.done {iterator_result(state,v.Value.Undefined,true)} else {
                if cursor.kind==3 {string_iterator_next(state,receiver,cursor)} else {
                    read_resolved(program,schedule(state,[w.Job{..w.job(109,receiver,cursor.source,0,cursor.kind),third:v.Value.Number(cursor.index)}]),cursor.source,array.length_key())
                }
            }
        },fn(unit)=>failure(state,c.Failure.Type)),fn(error)=>failure(state,error)),fn(unit)=>failure(state,c.Failure.Type));
}
fn iterator_update(state:State,receiver:v.Value,index:f64,done:Bool)->State {
    return h.identity(receiver).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>object.iterator.fold(fn(cursor)=>
        State{..state,objects:h.replace(state.objects,id,h.Object{..object,iterator:Some(if done {iterators.finish(cursor)} else {iterators.advance(cursor,index)})})},
        fn(unit)=>fault(state,c.Failure.InvalidState)),fn(error)=>fault(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn string_iterator_next(state:State,receiver:v.Value,cursor:iterators.Cursor)->State {
    if v.kind(cursor.source)!=5 {return fault(state,c.Failure.InvalidState);}
    let text=iterators.string_value(cursor.source);
    if cursor.index>=f64_from_u32(length(text)) {return iterator_result(iterator_update(state,receiver,cursor.index,true),v.Value.Undefined,true);}
    let index=number.uint32(cursor.index);
    let width=iterators.width(text,index);
    return iterator_result(iterator_update(state,receiver,cursor.index+f64_from_u32(width),false),v.Value.Text(text.drop(index).take(width)),false);
}
fn array_iterator_length(program:Program,state:State,job:w.Job,converted:c.Evaluation)->State {
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>array_iterator_ready(program,state,job,array.number(converted.value)));
}
fn array_iterator_ready(program:Program,state:State,job:w.Job,size:f64)->State {
    let index=array.number(job.third);
    if index>=size {return iterator_result(iterator_update(state,job.left,index,true),v.Value.Undefined,true);}
    let next=iterator_update(state,job.left,index+1f64,false);
    return if job.b==1 {iterator_result(next,v.Value.Number(index),false)} else {
        read_resolved(program,schedule(next,[w.Job{..job,operation:111}]),job.right,array.key(index))
    };
}
fn array_iterator_value(state:State,job:w.Job,value:v.Value)->State {
    if job.b!=2 {return iterator_result(state,value,false);}
    let pair=object_ops.value_array(state.objects,[job.third,value]);
    return iterator_result(State{..state,objects:pair.objects},v.Value.Object(pair.id),false);
}
// Iterator consumers cache next once, then perform ordinary next/done/value
// operations. Spread uses IteratorStepValue and does not synthesize a return()
// call when those operations throw. Pattern/loop closing is separate machinery.
fn spread_start(program:Program,state:State)->State {
    let n=length(state.stack);
    return if n<2 {fault(state,c.Failure.InvalidState)} else {
        read_resolved(program,schedule(pop(state,2),[w.job(100,state.stack.at_or(n-2,v.Value.Undefined),top(state),0,0)]),top(state),h.Key.Symbol(3))
    };
}
fn spread_next(program:Program,state:State,job:w.Job)->State {
    return call_value(program,schedule(state,[w.Job{..job,operation:104}]),job.third,job.right,[]);
}
fn spread_value(state:State,job:w.Job,value:v.Value)->State {
    return array_append(schedule(state,[w.Job{..job,operation:103}]),job.left,value,false);
}
fn iterator_work(program:Program,state:State,job:w.Job)->State {
    if job.operation==103 {return spread_next(program,state,job);}
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let value=top(state);
    let next=pop(state,1);
    if job.operation==100 {return call_value(program,schedule(next,[w.Job{..job,operation:101}]),value,job.right,[]);}
    if job.operation==101 {return if v.kind(value)!=7 {failure(next,c.Failure.Type)} else {
        read_resolved(program,schedule(next,[w.Job{..job,operation:102,right:value}]),value,h.Key.Text([110,101,120,116]))
    };}
    if job.operation==102 {return schedule(next,[w.Job{..job,operation:103,third:value}]);}
    if job.operation==104 {return if v.kind(value)!=7 {failure(next,c.Failure.Type)} else {
        read_resolved(program,schedule(next,[w.Job{..job,operation:105,arguments:[value]}]),value,h.Key.Text([100,111,110,101]))
    };}
    if job.operation==105 {return if v.truthy(value) {push(next,job.left)} else {
        read_resolved(program,schedule(next,[w.Job{..job,operation:106,arguments:[]}]),job.arguments.at_or(0,v.Value.Undefined),h.Key.Text([118,97,108,117,101]))
    };}
    if job.operation==106 {return spread_value(next,job,value);}
    if job.operation==107 {return iterator_allocate(next,value,if job.a==0 {0} else {if job.a==1 {1} else {2}});}
    if job.operation==108 {return if v.kind(value)!=5 {fault(next,c.Failure.InvalidState)} else {iterator_allocate(next,value,3)};}
    if job.operation==109 {return primitive(program,schedule(next,[w.Job{..job,operation:110}]),value,1);}
    if job.operation==110 {return array_iterator_length(program,next,job,array.to_length(value));}
    return array_iterator_value(next,job,value);
}
fn array_append(state:State,target:v.Value,value:v.Value,hole:Bool)->State {
    return h.identity(target).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>array_append_at(state,id,object,value,hole),fn(error)=>fault(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn array_append_at(state:State,id:u64,object:h.Object,value:v.Value,hole:Bool)->State {
    let size=h.array_size(object);
    if !object.array_exotic {return fault(state,c.Failure.InvalidState);}
    if size==4294967295 {return fault(state,c.Failure.Capability);}
    return mutation(state,h.define(state.objects,id,if hole {
        h.data(array.length_key(),v.Value.Number(f64_from_u32(size+1)),true,false,false)
    } else {h.data(object_ops.key(size),value,true,true,true)}));
}
fn array_builder(state:State,hole:Bool)->State {
    let n=length(state.stack);
    if hole {return if n==0 {fault(state,c.Failure.InvalidState)} else {array_append(state,top(state),v.Value.Undefined,true)};}
    return if n<2 {fault(state,c.Failure.InvalidState)} else {array_append(pop(state,1),state.stack.at_or(n-2,v.Value.Undefined),top(state),false)};
}
fn private_arguments(object:h.Object)->List<v.Value> {
    let initial:Buffer<v.Value>=buffer([]);
    return repeat_until(h.array_size(object),initial,fn(values)=>false,fn(index)=>fn(values)=>values.push(
        h.own(object.properties,object_ops.key(index)).fold(fn(item)=>item.value,fn(unit)=>v.Value.Undefined))).freeze();
}
fn dynamic_call(program:Program,state:State,mode:u32)->State {
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    return h.identity(top(state)).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>if !object.array_exotic {fault(state,c.Failure.InvalidState)} else {
        dynamic_arguments(program,pop(state,1),mode,private_arguments(object))
    },fn(error)=>fault(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn dynamic_arguments(program:Program,state:State,mode:u32,arguments:List<v.Value>)->State {
    let n=length(state.stack);
    let count:u32=if mode==1 {2} else {1};
    if n<count {return fault(state,c.Failure.InvalidState);}
    let callee=state.stack.at_or(n-count,v.Value.Undefined);
    let next=pop(state,count);
    if mode==2 {return schedule(next,[w.Job{..w.job(50,callee,callee,0,0),arguments:arguments}]);}
    if mode==3 {return schedule(next,[w.Job{..w.job(50,callee,state.new_target,0,0),arguments:arguments},w.job(58,current_cell(state).function,v.Value.Undefined,state.this_id,0)]);}
    return call_value(program,next,callee,if mode==1 {top(state)} else {v.Value.Undefined},arguments);
}

fn symbol_allocated(state:State,result:Result<symbols.Allocated,c.Failure>)->State {
    return result.fold(fn(value)=>push(State{..state,symbols:value.store},value.value),fn(error)=>failure(state,error));
}
fn symbol_native(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>)->State {
    let value=arguments.at_or(0,v.Value.Undefined);
    if code==4294967238 && v.kind(value)==0 {return symbol_allocated(state,symbols.fresh(state.symbols,None,None));}
    if code==4294967238 || code==4294967237 {return string_conversion(program,schedule(state,[w.job(99,v.Value.Undefined,v.Value.Undefined,code,0)]),value);}
    if code==4294967236 {return symbols.primitive(value).fold(fn(id)=>symbols.registry_key(state.symbols,id).fold(fn(key)=>push(state,key),fn(error)=>failure(state,error)),fn(error)=>failure(state,error));}
    return symbols.this_value(state.objects,receiver).fold(fn(id)=>symbol_method(state,code,id),fn(error)=>failure(state,error));
}
fn symbol_converted(state:State,code:u32,value:v.Value)->State {
    return if v.kind(value)!=5 {fault(state,c.Failure.InvalidState)} else {
        symbol_allocated(state,if code==4294967237 {symbols.intern(state.symbols,operations.text_value(value))} else {symbols.fresh(state.symbols,Some(operations.text_value(value)),None)})
    };
}
fn symbol_method(state:State,code:u32,id:u64)->State {
    if !symbols.valid(state.symbols,id) {return fault(state,c.Failure.InvalidState);}
    if code==4294967234 || code==4294967232 {return push(state,v.Value.Symbol(id));}
    if code==4294967233 {return symbols.description(state.symbols,id).fold(fn(value)=>push(state,value),fn(error)=>failure(state,error));}
    return symbols.descriptive(state.symbols,id).fold(fn(name)=>push(state,v.Value.Text(name)),fn(error)=>failure(state,error));
}

fn bound_native(program:Program,state:State,target:v.Value,arguments:List<v.Value>)->State {
    if !callable(state,target) {return failure(state,c.Failure.Type);}
    return h.parent(state.objects,target).fold(fn(prototype)=>bound_allocate(program,state,target,arguments,prototype),fn(error)=>failure(state,error));
}
fn bound_allocate(program:Program,state:State,target:v.Value,arguments:List<v.Value>,prototype:v.Value)->State {
    let id=word_widen_u32_to_u64(length(state.objects));
    let slots=bound_functions.Function{target:target,receiver:arguments.at_or(0,v.Value.Undefined),arguments:arguments.drop(1),constructable:constructable(program,state,target)};
    let object=h.Object{..h.empty(),prototype:h.identity(prototype),bound:Some(slots),call:Some(h.Closure{function:4294967239,environment:0,lexical_this:None,lexical_new_target:None,class_constructor:false,derived_constructor:false,object:id,home:None})};
    let allocated=h.allocate(state.objects,object);
    return schedule(State{..state,objects:allocated.objects},[w.job(97,target,v.Value.Object(allocated.id),length(slots.arguments),0)]);
}
fn bound_own_length(program:Program,state:State,job:w.Job)->State {
    return h.own_value(state.objects,job.left,array.length_key()).fold(fn(item)=>if item!=None {
        read_resolved(program,schedule(state,[w.Job{..job,operation:95}]),job.left,array.length_key())
    } else {schedule(state,[w.Job{..job,operation:98,third:v.Value.Number(0f64)}])},fn(error)=>failure(state,error));
}
fn bound_store(program:Program,state:State,job:w.Job,property:h.Property,complete:Bool)->State {
    return h.identity(job.right).fold(fn(id)=>bound_stored(program,state,job,h.define(state.objects,id,property),complete),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn bound_stored(program:Program,state:State,job:w.Job,change:h.Mutation,complete:Bool)->State {
    let next=State{..state,objects:change.objects};
    return change.failure.fold(fn(error)=>failure(next,error),fn(unit)=>if complete {push(next,job.right)} else {
        read_resolved(program,schedule(next,[w.Job{..job,operation:96}]),job.left,h.Key.Text([110,97,109,101]))
    });
}
fn bound_work(program:Program,state:State,job:w.Job)->State {
    if job.operation==97 {return bound_own_length(program,state,job);}
    if job.operation==98 {return bound_store(program,state,job,h.data(array.length_key(),job.third,false,false,true),false);}
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let value=top(state);
    let next=pop(state,1);
    if job.operation==95 {return schedule(next,[w.Job{..job,operation:98,third:v.Value.Number(bound_functions.arity(value,job.a))}]);}
    return bound_store(program,next,job,h.property([110,97,109,101],v.Value.Text(bound_functions.name(value)),false,false,true),true);
}
fn bound_call(program:Program,state:State,bound:bound_functions.Function,arguments:List<v.Value>)->State {
    return if !bound_functions.capacity(bound.arguments,arguments) {fault(state,c.Failure.Capability)} else {
        call_value(program,state,bound.target,bound.receiver,bound.arguments.concat(arguments))
    };
}
fn bound_construct(state:State,job:w.Job,bound:bound_functions.Function)->State {
    return if !bound_functions.capacity(bound.arguments,job.arguments) {fault(state,c.Failure.Capability)} else {
        schedule(state,[w.Job{..job,left:bound.target,right:if job.left==job.right {bound.target} else {job.right},arguments:bound.arguments.concat(job.arguments)}])
    };
}

fn call_list_job(operation:u32,context:call_list.State)->w.Job {
    return w.Job{..w.job(operation,v.Value.Undefined,v.Value.Undefined,0,0),call_list:Some(context)};
}
fn call_list_native(program:Program,state:State,code:u32,arguments:List<v.Value>)->State {
    let target=arguments.at_or(0,v.Value.Undefined);
    let construction=code==4294967242;
    let valid=if construction {constructable(program,state,target)} else {callable(state,target)};
    if !valid {return failure(state,c.Failure.Type);}
    let receiver=if construction {if length(arguments)>=3 {arguments.at_or(2,v.Value.Undefined)} else {target}} else {arguments.at_or(1,v.Value.Undefined)};
    if construction && !constructable(program,state,receiver) {return failure(state,c.Failure.Type);}
    let source=arguments.at_or(if construction {1} else {2},v.Value.Undefined);
    return call_list_collect(program,state,target,receiver,source,construction);
}
fn call_list_collect(program:Program,state:State,target:v.Value,receiver:v.Value,source:v.Value,construction:Bool)->State {
    if v.kind(source)!=7 {return failure(state,c.Failure.Type);}
    let context=call_list.start(target,receiver,source,construction);
    return read_resolved(program,schedule(state,[call_list_job(91,context)]),source,array.length_key());
}
fn function_apply(program:Program,state:State,target:v.Value,arguments:List<v.Value>)->State {
    if !callable(state,target) {return failure(state,c.Failure.Type);}
    let receiver=arguments.at_or(0,v.Value.Undefined);
    let source=arguments.at_or(1,v.Value.Undefined);
    return if v.kind(source)<=1 {call_value(program,state,target,receiver,[])} else {call_list_collect(program,state,target,receiver,source,false)};
}
fn call_list_next(program:Program,state:State,context:call_list.State)->State {
    if context.cursor>=context.size {return if context.construct {
        schedule(state,[w.Job{..w.job(50,context.callee,context.receiver,0,0),arguments:context.values}])
    } else {call_value(program,state,context.callee,context.receiver,context.values)};}
    // The current Ink List representation has a Word-sized count. Reaching
    // capacity is an explicit VM resource fault, not a truncated argument list
    // or a catchable source exception. Earlier Gets/throws still occur first.
    if length(context.values)==4294967295 {return fault(state,c.Failure.Capability);}
    return read_resolved(program,schedule(state,[call_list_job(94,context)]),context.source,array.key(context.cursor));
}
fn call_list_length(state:State,context:call_list.State,converted:c.Evaluation)->State {
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>schedule(state,[call_list_job(93,call_list.State{..context,size:array.number(converted.value)})]));
}
fn call_list_returned(program:Program,state:State,operation:u32,context:call_list.State,value:v.Value)->State {
    if operation==91 {return primitive(program,schedule(state,[call_list_job(92,context)]),value,1);}
    if operation==92 {return call_list_length(state,context,array.to_length(value));}
    return schedule(state,[call_list_job(93,call_list.append(context,value))]);
}
fn call_list_work(program:Program,state:State,job:w.Job)->State {
    return job.call_list.fold(fn(context)=>if job.operation==93 {call_list_next(program,state,context)} else {
        if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {call_list_returned(program,pop(state,1),job.operation,context,top(state))}
    },fn(unit)=>fault(state,c.Failure.InvalidState));
}

fn aggregate_job(operation:u32,context:aggregates.State)->w.Job {
    return w.Job{..w.job(operation,v.Value.Undefined,v.Value.Undefined,0,0),aggregate:Some(context)};
}
fn aggregate_schedule(state:State,context:aggregates.State)->State {return schedule(state,[aggregate_job(80,context)]);}
fn aggregate_box(state:State,context:aggregates.State,source:v.Value)->State {
    return native_value_of(schedule(state,[aggregate_job(81,context)]),source);
}
fn aggregate_definitions(state:State,target:v.Value,properties:v.Value)->State {
    return aggregate_box(state,aggregates.empty(0,target),properties);
}
// The exclusion object is compiler-private data, populated with own data
// properties after each single ToPropertyKey conversion. Reading its keys has
// no source callbacks. The copied source retains all normal observable reads.
fn copy_data(state:State)->State {
    let n=length(state.stack);
    if n<3 {return fault(state,c.Failure.InvalidState);}
    let target=state.stack.at_or(n-3,v.Value.Undefined);
    let source=state.stack.at_or(n-2,v.Value.Undefined);
    return h.identity(top(state)).fold(fn(id)=>h.object(state.objects,id).fold(fn(mask)=>
        copy_data_ready(pop(state,3),target,source,mask.properties.map(fn(item)=>item.key)),
        fn(error)=>fault(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn copy_data_ready(state:State,target:v.Value,source:v.Value,excluded:List<h.Key>)->State {
    return if v.kind(target)!=7 {fault(state,c.Failure.InvalidState)} else {
        if v.kind(source)<=1 {push(state,target)} else {
            aggregate_box(state,aggregates.State{..aggregates.empty(9,target),excluded:excluded},source)
        }
    };
}
fn aggregate_native(state:State,code:u32,arguments:List<v.Value>)->State {
    let target=arguments.at_or(0,v.Value.Undefined);
    if code==4294967259 {return if v.kind(target)!=7 {failure(state,c.Failure.Type)} else {aggregate_definitions(state,target,arguments.at_or(1,v.Value.Undefined))};}
    if code==4294967256 {return native_value_of(schedule(state,[aggregate_job(84,aggregates.State{..aggregates.empty(4,v.Value.Undefined),sources:arguments.drop(1)})]),target);}
    if code==4294967258 || code==4294967257 || code==4294967251 {
        let mode:u32=if code==4294967258 {1} else {if code==4294967257 {2} else {3}};
        return aggregate_box(state,aggregates.empty(mode,v.Value.Undefined),target);
    }
    let mode:u32=if code==4294967254 {5} else {if code==4294967255 {6} else {if code==4294967252 {7} else {8}}};
    return if v.kind(target)!=7 {push(state,if mode>=7 {v.Value.Boolean(true)} else {target})} else {aggregate_integrity_start(state,aggregates.empty(mode,target))};
}
fn aggregate_integrity_start(state:State,context:aggregates.State)->State {
    return h.identity(context.target).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>if context.mode>=7 {
        if object.extensible {push(state,v.Value.Boolean(false))} else {aggregate_keys(state,context,context.target)}
    } else {aggregate_prevented(state,context,object_ops.prevent_extensions(state.objects,id))},fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn aggregate_prevented(state:State,context:aggregates.State,result:descriptors.Defined)->State {
    let next=State{..state,objects:result.objects};
    return result.failure.fold(fn(error)=>failure(next,error),fn(unit)=>if !result.accepted {failure(next,c.Failure.Type)} else {aggregate_keys(next,context,context.target)});
}
fn aggregate_keys(state:State,context:aggregates.State,source:v.Value)->State {
    return h.identity(source).fold(fn(id)=>object_ops.own_keys(state.objects,id).fold(fn(keys)=>aggregate_prepared(state,aggregates.State{..context,source:source,keys:keys,cursor:0}),fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn aggregate_prepared(state:State,context:aggregates.State)->State {
    if context.mode==3 {
        let output=h.literal(state.objects);
        return aggregate_schedule(State{..state,objects:output.objects},aggregates.State{..context,target:v.Value.Object(output.id)});
    }
    return aggregate_schedule(state,context);
}
fn aggregate_next(program:Program,state:State,context:aggregates.State)->State {
    if context.mode==0 && context.applying {
        let item=context.definitions.at_or(context.cursor,aggregates.missing());
        return if context.cursor>=length(context.definitions) {push(state,context.target)} else {aggregate_apply(state,context,item.key,item.descriptor)};
    }
    if context.mode==4 && v.kind(context.source)==0 {return aggregate_assign_source(state,context);}
    if context.cursor>=length(context.keys) {return aggregate_complete(state,context);}
    let key=aggregates.current(context);
    if context.mode==9 && foldl(context.excluded,false,fn(item)=>fn(found)=>found || item==key) {return aggregate_schedule(state,aggregates.next(context));}
    if (context.mode==1 || context.mode==2) && namespaces.symbolic(key) {return aggregate_schedule(state,aggregates.next(context));}
    if context.mode==5 {return aggregate_apply(state,context,key,descriptors.Descriptor{..descriptors.empty(),configurable:Some(false)});}
    return namespaces.own(state.objects,state.environments,context.source,key).fold(fn(item)=>item.fold(fn(item)=>
        aggregate_property(program,state,context,key,item),fn(unit)=>aggregate_schedule(state,aggregates.next(context))),fn(error)=>failure(state,error));
}
fn aggregate_complete(state:State,context:aggregates.State)->State {
    if context.mode==0 {return aggregate_schedule(state,aggregates.State{..context,applying:true,cursor:0});}
    if context.mode==1 || context.mode==2 {return allocated(state,object_ops.value_array(state.objects,context.values));}
    if context.mode==4 {return aggregate_schedule(state,aggregates.State{..context,source:v.Value.Undefined,keys:[],cursor:0});}
    return push(state,if context.mode==7 || context.mode==8 {v.Value.Boolean(true)} else {context.target});
}
fn aggregate_assign_source(state:State,context:aggregates.State)->State {
    if context.source_cursor>=length(context.sources) {return push(state,context.target);}
    let source=context.sources.at_or(context.source_cursor,v.Value.Undefined);
    let next=aggregates.State{..context,source_cursor:context.source_cursor+1};
    return if v.kind(source)<=1 {aggregate_schedule(state,next)} else {aggregate_box(state,next,source)};
}
fn aggregate_property(program:Program,state:State,context:aggregates.State,key:h.Key,item:h.Property)->State {
    if context.mode==3 {return aggregate_descriptor(state,context,key,item);}
    if context.mode==6 {return aggregate_apply(state,context,key,descriptors.Descriptor{..descriptors.empty(),configurable:Some(false),writable:if item.accessor {None} else {Some(false)}});}
    if context.mode==7 || context.mode==8 {return if item.configurable || (context.mode==8 && !item.accessor && item.writable) {push(state,v.Value.Boolean(false))} else {aggregate_schedule(state,aggregates.next(context))};}
    if !item.enumerable {return aggregate_schedule(state,aggregates.next(context));}
    return read_resolved(program,schedule(state,[aggregate_job(if context.mode==0 {82} else {83},context)]),context.source,key);
}
fn aggregate_descriptor(state:State,context:aggregates.State,key:h.Key,item:h.Property)->State {
    if item.reserved {return fault(state,c.Failure.Capability);}
    let converted=object_ops.descriptor(state.objects,item);
    return h.identity(context.target).fold(fn(id)=>aggregate_schedule(mutation(State{..state,objects:converted.objects},
        h.define(converted.objects,id,h.data(key,v.Value.Object(converted.id),true,true,true))),aggregates.next(context)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn aggregate_apply(state:State,context:aggregates.State,key:h.Key,descriptor:descriptors.Descriptor)->State {
    return schedule(state,[w.Job{..w.job(70,context.target,object_ops.key_value(key),4294967259,0),descriptor:descriptor,aggregate:Some(context)}]);
}
fn aggregate_defined(state:State,context:aggregates.State,result:descriptors.Defined)->State {
    let next=State{..state,objects:result.objects};
    return result.failure.fold(fn(error)=>failure(next,error),fn(unit)=>if !result.accepted {failure(next,c.Failure.Type)} else {aggregate_schedule(next,aggregates.next(context))});
}
fn aggregate_descriptor_value(state:State,context:aggregates.State,value:v.Value)->State {
    return if v.kind(value)!=7 {failure(state,c.Failure.Type)} else {
        schedule(state,[w.Job{..w.job(68,context.target,object_ops.key_value(aggregates.current(context)),4294967259,0),third:value,aggregate:Some(context)}])
    };
}
fn aggregate_value(program:Program,state:State,context:aggregates.State,value:v.Value)->State {
    if context.mode==9 {return h.identity(context.target).fold(fn(id)=>aggregate_schedule(mutation(state,
        h.define(state.objects,id,h.data(aggregates.current(context),value,true,true,true))),aggregates.next(context)),fn(unit)=>fault(state,c.Failure.InvalidState));}
    if context.mode==4 {return write_resolved(program,aggregate_schedule(state,aggregates.next(context)),context.target,aggregates.current(context),value);}
    if context.mode==2 {
        let entry=object_ops.value_array(state.objects,[object_ops.key_value(aggregates.current(context)),value]);
        return aggregate_schedule(State{..state,objects:entry.objects},aggregates.State{..aggregates.next(context),values:context.values.concat([v.Value.Object(entry.id)])});
    }
    return aggregate_schedule(state,aggregates.State{..aggregates.next(context),values:context.values.concat([value])});
}
fn aggregate_work(program:Program,state:State,job:w.Job)->State {
    return job.aggregate.fold(fn(context)=>if job.operation==80 {aggregate_next(program,state,context)} else {
        if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {aggregate_returned(program,pop(state,1),job.operation,context,top(state))}
    },fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn aggregate_returned(program:Program,state:State,operation:u32,context:aggregates.State,value:v.Value)->State {
    if operation==81 {return aggregate_keys(state,context,value);}
    if operation==82 {return aggregate_descriptor_value(state,context,value);}
    if operation==83 {return aggregate_value(program,state,context,value);}
    return aggregate_schedule(state,aggregates.State{..context,target:value});
}
fn legacy_set_prototype(state:State,receiver:v.Value,prototype:v.Value)->State {
    if v.kind(receiver)<=1 {return failure(state,c.Failure.Type);}
    if (v.kind(prototype)!=7 && v.kind(prototype)!=1) || v.kind(receiver)!=7 {return push(state,v.Value.Undefined);}
    return h.identity(receiver).fold(fn(id)=>reflection_result(state,object_ops.set_prototype(state.objects,id,h.identity(prototype)),v.Value.Undefined,true),fn(unit)=>fault(state,c.Failure.InvalidState));
}
// The legacy accessor helpers operate on descriptors, without invoking the
// inspected accessor. Prototype traversal crosses a work boundary per object.
fn prototype_native(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>)->State {
    if code==4294967248 {return read_resolved(program,schedule(state,[w.job(88,receiver,v.Value.Undefined,0,0)]),receiver,h.Key.Text([116,111,83,116,114,105,110,103]));}
    return native_value_of(schedule(state,[w.Job{..w.job(85,v.Value.Undefined,v.Value.Undefined,code,0),arguments:arguments}]),receiver);
}
fn prototype_boxed(program:Program,state:State,job:w.Job,value:v.Value)->State {
    let accessor=job.arguments.at_or(1,v.Value.Undefined);
    if (job.a==4294967247 || job.a==4294967246) && !callable(state,accessor) {return failure(state,c.Failure.Type);}
    return key(program,schedule(state,[w.Job{..job,operation:86,left:value}]),job.arguments.at_or(0,v.Value.Undefined));
}
fn prototype_key(state:State,job:w.Job,key:h.Key)->State {
    if job.a==4294967247 || job.a==4294967246 {
        let accessor:Option<v.Value>=Some(job.arguments.at_or(1,v.Value.Undefined));
        let descriptor=descriptors.Descriptor{..descriptors.empty(),enumerable:Some(true),configurable:Some(true),
            getter:if job.a==4294967247 {accessor} else {None},setter:if job.a==4294967246 {accessor} else {None}};
        return schedule(state,[w.Job{..job,operation:70,right:object_ops.key_value(key),descriptor:descriptor}]);
    }
    return schedule(state,[w.Job{..job,operation:87,right:object_ops.key_value(key),b:0}]);
}
fn prototype_lookup(state:State,job:w.Job,key:h.Key)->State {
    if job.b>=length(state.objects) {return fault(state,c.Failure.InvalidState);}
    return namespaces.own(state.objects,state.environments,job.left,key).fold(fn(found)=>found.fold(fn(item)=>
        if item.reserved {fault(state,c.Failure.Capability)} else {push(state,if !item.accessor {v.Value.Undefined} else {if job.a==4294967245 {item.getter} else {item.setter}})},
        fn(unit)=>h.parent(state.objects,job.left).fold(fn(parent)=>if v.kind(parent)==1 {push(state,v.Value.Undefined)} else {
            schedule(state,[w.Job{..job,left:parent,b:job.b+1}])
        },fn(error)=>failure(state,error))),fn(error)=>failure(state,error));
}
fn prototype_work(program:Program,state:State,job:w.Job)->State {
    if job.operation==87 {return h.primitive_key(job.right).fold(fn(key)=>prototype_lookup(state,job,key),fn(error)=>failure(state,error));}
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let value=top(state);
    let next=pop(state,1);
    if job.operation==85 {return prototype_boxed(program,next,job,value);}
    if job.operation==86 {return h.primitive_key(value).fold(fn(key)=>prototype_key(next,job,key),fn(error)=>failure(next,error));}
    return call_value(program,next,value,job.left,[]);
}

// Intrinsic identities dispatch here after ordinary property lookup and calls.
// The source compiler does not recognize Object/Reflect member expressions.
fn object_constructor(state:State,value:v.Value)->State {
    return if v.kind(value)<=1 {allocated(state,h.literal(state.objects))} else {native_value_of(state,value)};
}
fn reflection_native(program:Program,state:State,code:u32,arguments:List<v.Value>)->State {
    let target=arguments.at_or(0,v.Value.Undefined);
    if code==4294967283 {return object_constructor(state,target);}
    if code==4294967272 {return push(state,v.Value.Boolean(equality.same_value(target,arguments.at_or(1,v.Value.Undefined))));}
    if code==4294967273 {return object_create(state,target,arguments.at_or(1,v.Value.Undefined));}
    if code==4294967276 {return reflection_set_prototype(state,target,arguments.at_or(1,v.Value.Undefined),true);}
    if code==4294967275 && v.kind(target)!=7 {return push(state,v.Value.Boolean(false));}
    if code==4294967274 && v.kind(target)!=7 {return push(state,target);}
    if code==4294967282 || code<=4294967270 {
        return if v.kind(target)!=7 {failure(state,c.Failure.Type)} else {reflection_dispatch(program,state,code,target,arguments)};
    }
    return native_value_of(schedule(state,[w.Job{..w.job(74,v.Value.Undefined,v.Value.Undefined,code,0),arguments:arguments}]),target);
}
fn object_create(state:State,prototype:v.Value,properties:v.Value)->State {
    if v.kind(prototype)!=7 && v.kind(prototype)!=1 {return failure(state,c.Failure.Type);}
    let created=h.allocate(state.objects,h.Object{..h.empty(),prototype:h.identity(prototype)});
    let next=State{..state,objects:created.objects};
    return if v.kind(properties)==0 {push(next,v.Value.Object(created.id))} else {aggregate_definitions(next,v.Value.Object(created.id),properties)};
}
fn reflection_dispatch(program:Program,state:State,code:u32,target:v.Value,arguments:List<v.Value>)->State {
    if code==4294967277 || code==4294967267 {return h.parent(state.objects,target).fold(fn(value)=>push(state,value),fn(error)=>failure(state,error));}
    if code==4294967266 {return reflection_set_prototype(state,target,arguments.at_or(1,v.Value.Undefined),false);}
    if code==4294967275 || code==4294967265 {return h.identity(target).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>push(state,v.Value.Boolean(object.extensible)),fn(error)=>failure(state,error)),fn(unit)=>failure(state,c.Failure.Type));}
    if code==4294967274 || code==4294967264 {return h.identity(target).fold(fn(id)=>reflection_result(state,object_ops.prevent_extensions(state.objects,id),target,code==4294967274),fn(unit)=>failure(state,c.Failure.Type));}
    if code==4294967280 || code==4294967279 || code==4294967278 || code==4294967268 {return reflection_keys(state,target,code);}
    return key(program,schedule(state,[w.Job{..w.job(67,target,v.Value.Undefined,code,0),arguments:arguments}]),arguments.at_or(1,v.Value.Undefined));
}
fn reflection_result(state:State,result:descriptors.Defined,value:v.Value,throwing:Bool)->State {
    let next=State{..state,objects:result.objects};
    return result.failure.fold(fn(error)=>failure(next,error),fn(unit)=>if !result.accepted && throwing {failure(next,c.Failure.Type)} else {
        push(next,if throwing {value} else {v.Value.Boolean(result.accepted)})
    });
}
fn reflection_set_prototype(state:State,target:v.Value,prototype:v.Value,throwing:Bool)->State {
    if (throwing && v.kind(target)<=1) || (!throwing && v.kind(target)!=7) {return failure(state,c.Failure.Type);}
    if v.kind(prototype)!=7 && v.kind(prototype)!=1 {return failure(state,c.Failure.Type);}
    return if v.kind(target)!=7 {push(state,target)} else {h.identity(target).fold(fn(id)=>
        reflection_result(state,object_ops.set_prototype(state.objects,id,h.identity(prototype)),target,throwing),fn(unit)=>fault(state,c.Failure.InvalidState))};
}
fn reflection_keys(state:State,target:v.Value,code:u32)->State {
    return h.identity(target).fold(fn(id)=>object_ops.own_keys(state.objects,id).fold(fn(keys)=>reflection_keys_ready(state,target,code,keys),fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn reflection_keys_ready(state:State,target:v.Value,code:u32,keys:List<h.Key>)->State {
    if code==4294967278 {
        let output=h.array(state.objects,0);
        return schedule(State{..state,objects:output.objects},[w.Job{..w.job(75,target,v.Value.Undefined,code,0),third:v.Value.Object(output.id),arguments:keys.map(fn(key)=>object_ops.key_value(key))}]);
    }
    let empty:Buffer<v.Value>=buffer([]);
    let selected=foldl(keys,empty,fn(key)=>fn(items)=>if code==4294967268 || (code==4294967279)==namespaces.symbolic(key) {items.push(object_ops.key_value(key))} else {items}).freeze();
    return allocated(state,object_ops.value_array(state.objects,selected));
}
fn reflection_key(program:Program,state:State,job:w.Job,key:h.Key)->State {
    if job.a==4294967282 || job.a==4294967270 {
        let attributes=job.arguments.at_or(2,v.Value.Undefined);
        return if v.kind(attributes)!=7 {failure(state,c.Failure.Type)} else {
            schedule(state,[w.Job{..job,operation:68,right:object_ops.key_value(key),third:attributes,b:0,descriptor:descriptors.empty()}])
        };
    }
    if job.a==4294967281 || job.a==4294967269 {return schedule(state,[w.Job{..job,operation:89,right:object_ops.key_value(key)}]);}
    if job.a==4294967271 {return namespaces.own(state.objects,state.environments,job.left,key).fold(fn(found)=>push(state,v.Value.Boolean(found!=None)),fn(error)=>failure(state,error));}
    if job.a==4294967263 {return h.descriptor(state.objects,job.left,key).fold(fn(found)=>push(state,v.Value.Boolean(found!=None)),fn(error)=>failure(state,error));}
    if job.a==4294967262 {return h.descriptor(state.objects,job.left,key).fold(fn(found)=>read_descriptor(program,state,
        if length(job.arguments)>=3 {job.arguments.at_or(2,v.Value.Undefined)} else {job.left},found),fn(error)=>failure(state,error));}
    if job.a==4294967261 {return reflection_set(program,state,job.left,
        if length(job.arguments)>=4 {job.arguments.at_or(3,v.Value.Undefined)} else {job.left},key,job.arguments.at_or(2,v.Value.Undefined));}
    if job.a==4294967260 {return h.identity(job.left).fold(fn(id)=>reflection_delete(state,id,key),fn(unit)=>fault(state,c.Failure.InvalidState));}
    return fault(state,c.Failure.InvalidState);
}
fn reflection_delete(state:State,id:u64,key:h.Key)->State {
    return h.object(state.objects,id).fold(fn(object)=>if h.reserved(id,key) && h.own_object(object,key)==None {fault(state,c.Failure.Capability)} else {
        reflection_result(state,descriptors.mutation(h.erase(state.objects,id,key)),v.Value.Undefined,false)
    },fn(error)=>failure(state,error));
}
fn reflection_own(state:State,job:w.Job,key:h.Key)->State {
    return namespaces.own(state.objects,state.environments,job.left,key).fold(fn(item)=>item.fold(fn(item)=>
        if item.reserved {fault(state,c.Failure.Capability)} else {schedule(state,[w.Job{..job,operation:90,descriptor:descriptors.captured(item)}])},
        fn(unit)=>push(state,v.Value.Undefined)),fn(error)=>failure(state,error));
}
fn descriptor_next(program:Program,state:State,job:w.Job)->State {
    if job.b>=6 {return if descriptors.mixed(job.descriptor) {failure(state,c.Failure.Type)} else {
        job.aggregate.fold(fn(context)=>aggregate_schedule(state,aggregates.collected(context,job.descriptor)),
            fn(unit)=>schedule(state,[w.Job{..job,operation:70}]))
    };}
    let field=descriptors.field(job.b);
    return h.descriptor(state.objects,job.third,field).fold(fn(found)=>if found!=None {
        read_resolved(program,schedule(state,[w.Job{..job,operation:69}]),job.third,field)
    } else {schedule(state,[w.Job{..job,b:job.b+1}])},fn(error)=>failure(state,error));
}
fn descriptor_value(state:State,job:w.Job,value:v.Value)->State {
    if job.b>=4 && v.kind(value)!=0 && !callable(state,value) {return failure(state,c.Failure.Type);}
    return schedule(state,[w.Job{..job,operation:68,b:job.b+1,descriptor:descriptors.set(job.descriptor,job.b,value)}]);
}
fn reflection_apply(program:Program,state:State,job:w.Job)->State {
    return h.primitive_key(job.right).fold(fn(key)=>if h.is_array(state.objects,job.left) && h.named(key,[108,101,110,103,116,104]) && job.descriptor.value!=None {
        primitive(program,schedule(state,[w.Job{..job,operation:71}]),descriptors.value_or(job.descriptor.value,v.Value.Undefined),1)
    } else {reflection_define(state,job,key)},fn(error)=>failure(state,error));
}
fn reflection_define(state:State,job:w.Job,key:h.Key)->State {
    return h.identity(job.left).fold(fn(id)=>reflection_defined(state,job,
        descriptors.define(state.objects,state.environments,id,key,job.descriptor)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn reflection_defined(state:State,job:w.Job,result:descriptors.Defined)->State {
    let legacy=job.a==4294967247 || job.a==4294967246;
    return job.aggregate.fold(fn(context)=>aggregate_defined(state,context,result),fn(unit)=>reflection_result(state,result,
        if legacy {v.Value.Undefined} else {job.left},legacy || job.a==4294967282));
}
fn descriptor_length_first(program:Program,state:State,job:w.Job,value:v.Value)->State {
    let converted=operations.to_number(value);
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>primitive(program,
        schedule(state,[w.Job{..job,operation:72,b:number.uint32(array.number(converted.value))}]),descriptors.value_or(job.descriptor.value,v.Value.Undefined),1));
}
fn descriptor_length_second(state:State,job:w.Job,value:v.Value)->State {
    let converted=operations.to_number(value);
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>if array.number(converted.value)!=f64_from_u32(job.b) {failure(state,c.Failure.Range)} else {
        h.primitive_key(job.right).fold(fn(key)=>reflection_define(state,w.Job{..job,descriptor:descriptors.Descriptor{..job.descriptor,value:Some(v.Value.Number(f64_from_u32(job.b)))}},key),fn(error)=>failure(state,error))
    });
}
fn reflection_set(program:Program,state:State,target:v.Value,receiver:v.Value,key:h.Key,value:v.Value)->State {
    return h.set_descriptor(state.objects,target,key).fold(fn(found)=>found.fold(fn(item)=>
        if item.reserved {fault(state,c.Failure.Capability)} else {if item.accessor {
            if v.kind(item.setter)==0 {push(state,v.Value.Boolean(false))} else {
                call_value(program,schedule(state,[w.job(73,v.Value.Undefined,v.Value.Undefined,0,0)]),item.setter,receiver,[value])
            }
        } else {if item.writable {reflection_set_receiver(program,state,receiver,key,value)} else {push(state,v.Value.Boolean(false))}}},
        fn(unit)=>reflection_set_receiver(program,state,receiver,key,value)),fn(error)=>if error==c.Failure.Type {push(state,v.Value.Boolean(false))} else {failure(state,error)});
}
fn reflection_set_receiver(program:Program,state:State,receiver:v.Value,key:h.Key,value:v.Value)->State {
    return schedule(state,[w.Job{..w.job(78,receiver,object_ops.key_value(key),0,0),third:value}]);
}
fn reflection_receiver_ready(program:Program,state:State,receiver:v.Value,key:h.Key,value:v.Value)->State {
    if v.kind(receiver)!=7 {return push(state,v.Value.Boolean(false));}
    return namespaces.own(state.objects,state.environments,receiver,key).fold(fn(found)=>found.fold(fn(item)=>
        if item.reserved {fault(state,c.Failure.Capability)} else {if item.accessor || !item.writable {push(state,v.Value.Boolean(false))} else {
            schedule(state,[w.Job{..w.job(70,receiver,object_ops.key_value(key),4294967261,0),descriptor:descriptors.Descriptor{..descriptors.empty(),value:Some(value)}}])
        }},fn(unit)=>schedule(state,[w.Job{..w.job(70,receiver,object_ops.key_value(key),4294967261,0),
            descriptor:descriptors.Descriptor{..descriptors.empty(),value:Some(value),writable:Some(true),enumerable:Some(true),configurable:Some(true)}}])),fn(error)=>failure(state,error));
}
fn enumerable_key(state:State,job:w.Job)->State {
    if job.b>=length(job.arguments) {return push(state,job.third);}
    let raw=job.arguments.at_or(job.b,v.Value.Undefined);
    let next=schedule(state,[w.Job{..job,b:job.b+1}]);
    if v.kind(raw)==6 {return next;}
    return h.primitive_key(raw).fold(fn(key)=>namespaces.own(state.objects,state.environments,job.left,key).fold(fn(found)=>found.fold(fn(item)=>
        if item.enumerable {append_key(next,job.third,raw)} else {next},fn(unit)=>next),fn(error)=>failure(next,error)),fn(error)=>failure(next,error));
}
fn append_key(state:State,target:v.Value,value:v.Value)->State {
    return h.identity(target).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>
        mutation(state,h.write(state.objects,id,object_ops.key(h.array_size(object)),value)),fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn reflection_work(program:Program,state:State,job:w.Job)->State {
    if job.operation==68 {return descriptor_next(program,state,job);}
    if job.operation==70 {return reflection_apply(program,state,job);}
    if job.operation==73 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {push(pop(state,1),v.Value.Boolean(true))};}
    if job.operation==75 {return enumerable_key(state,job);}
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let value=top(state);
    let next=pop(state,1);
    if job.operation==67 {return h.primitive_key(value).fold(fn(key)=>reflection_key(program,next,job,key),fn(error)=>failure(next,error));}
    if job.operation==69 {return descriptor_value(next,job,value);}
    if job.operation==71 {return descriptor_length_first(program,next,job,value);}
    if job.operation==72 {return descriptor_length_second(next,job,value);}
    return reflection_dispatch(program,next,job.a,value,job.arguments);
}

record Instruction { operation:u32, a:u32, b:u32, value:v.Value, }
// Compact ordinary constructors keep generated source below elaboration bounds.
// They create exactly the same instruction data as explicit record literals.
fn op(operation:u32)->Instruction {return op_a(operation,0);}
fn op_a(operation:u32,a:u32)->Instruction {return op_ab(operation,a,0);}
fn op_ab(operation:u32,a:u32,b:u32)->Instruction {return Instruction{operation:operation,a:a,b:b,value:v.Value.Undefined};}
fn op_value(value:v.Value)->Instruction {return Instruction{operation:0,a:0,b:0,value:value};}
// Compact generated instruction data. The frontend falls back to explicit
// records outside these encoding ranges; source/program word domains do not
// shrink. Decode to the same ordinary Instruction records before execution.
fn packed_instruction(word:u32,values:List<v.Value>)->Instruction {
    let operation=rem_or(word,64,0);
    let a=rem_or(quot_or(word,64,0),65536,0);
    let b=quot_or(word,4194304,0);
    return if operation==0 {op_value(values.at_or(a,v.Value.Undefined))} else {op_ab(operation,a,b)};
}
fn packed_instructions(words:List<u32>,values:List<v.Value>)->List<Instruction> {
    return words.map(fn(word)=>packed_instruction(word,values));
}
fn packed_instruction_pairs(words:List<u64>,values:List<v.Value>,size:u32)->List<Instruction> {
    let initial:Buffer<Instruction>=buffer([]);
    return foldl(words,initial,fn(word)=>fn(output)=>
        output.push(packed_instruction(word_narrow_u64_to_u32(word),values))
              .push(packed_instruction(word_narrow_u64_to_u32(wrapping_shr(word,32)),values))).freeze().take(size);
}
record Function { entry:u32, parameters:List<u32>, name:List<u32>, arrow:Bool, constructable:Bool, parameter_code:Bool, arity:u32, }
fn function_info(entry:u32,parameters:List<u32>,name:List<u32>,flags:u32)->Function {
    return Function{entry:entry,parameters:parameters,name:name,arrow:rem_or(flags,2,0)==1,constructable:flags>=2,parameter_code:false,arity:length(parameters)};
}
fn parameter_function_info(entry:u32,parameters:List<u32>,name:List<u32>,flags:u32,arity:u32)->Function {
    return Function{..function_info(entry,parameters,name,flags),parameter_code:true,arity:arity};
}
fn name_word(word:u64)->List<u32> {
    return [word_narrow_u64_to_u32(word & 65535),word_narrow_u64_to_u32(wrapping_shr(word,16) & 65535),
        word_narrow_u64_to_u32(wrapping_shr(word,32) & 65535),word_narrow_u64_to_u32(wrapping_shr(word,48) & 65535)];
}
fn name_words(words:List<u64>,size:u32)->List<u32> {
    let initial:List<u32>=[];
    return foldl(words,initial,fn(word)=>fn(name)=>name.concat(name_word(word))).take(size);
}
// Exact generated function metadata, reconstructed before execution. Every
// four words carry entry/arity, parameter span, UTF-16 name span and flags.
// Packing source data does not change the executable Function/Program schema.
fn function_table_item(words:List<u64>,parameters:List<u32>,chars:List<u32>,base:u32)->Function {
    let entry=words.at_or(base,0);
    let params=words.at_or(base+1,0);
    let name=words.at_or(base+2,0);
    let flags=words.at_or(base+3,0);
    return Function{
        entry:word_narrow_u64_to_u32(entry),arity:word_narrow_u64_to_u32(wrapping_shr(entry,32)),
        parameters:parameters.drop(word_narrow_u64_to_u32(params)).take(word_narrow_u64_to_u32(wrapping_shr(params,32))),
        name:chars.drop(word_narrow_u64_to_u32(name)).take(word_narrow_u64_to_u32(wrapping_shr(name,32))),
        arrow:(flags & 1)==1,constructable:(flags & 2)==2,parameter_code:(flags & 4)==4,
    };
}
fn function_table(words:List<u64>,parameters:List<u32>,names:List<u64>,name_size:u32)->List<Function> {
    let chars=name_words(names,name_size);
    let initial:Buffer<Function>=buffer([]);
    return repeat_until(wrapping_shr(length(words),2),initial,fn(items)=>false,
        fn(index)=>fn(items)=>items.push(function_table_item(words,parameters,chars,index*4))).freeze();
}
record Program { version:u32, code:List<Instruction>, functions:List<Function>, names:List<List<u32>>, }
enum Status { Running, Done, Thrown, Fault, }
record Frame { pc:u32, environment:u32, stack_base:u32, reference_base:u32, handler_base:u32, this_id:u32, jobs:List<w.Job>, new_target:v.Value, constructed:Option<v.Value>, derived:Bool, arguments:List<v.Value>, }
record Handler { pc:u32, environment:u32, stack_base:u32, reference_base:u32, frame_depth:u32, this_id:u32, jobs:List<w.Job>, new_target:v.Value, }
record State {
    pc:u32, environment:u32, environments:List<e.Environment>, objects:List<h.Object>,
    stack:List<v.Value>, references:List<w.Reference>, frames:List<Frame>, handlers:List<Handler>,
    status:Status, result:v.Value, failure:Option<c.Failure>, steps:Int, this_id:u32, jobs:List<w.Job>, new_target:v.Value, this_cells:List<receivers.Cell>, symbols:symbols.Store, iterator_prototypes:iterators.Prototypes, arguments_intrinsics:arguments_objects.Intrinsics, collection_intrinsics:collections.Intrinsics, weak_store:weak_collections.Store, weak_intrinsics:weak_collections.Intrinsics,
}
record Parameters { state:State, index:u32, }

fn missing_instruction()->Instruction { return Instruction{operation:4294967295,a:0,b:0,value:v.Value.Undefined}; }
fn missing_function()->Function { return Function{entry:4294967295,parameters:[],name:[],arrow:false,constructable:false,parameter_code:false,arity:0}; }
fn missing_frame()->Frame { return Frame{pc:4294967295,environment:0,stack_base:0,reference_base:0,handler_base:0,this_id:0,jobs:[],new_target:v.Value.Undefined,constructed:None,derived:false,arguments:[]}; }
fn missing_handler()->Handler { return Handler{pc:4294967295,environment:0,stack_base:0,reference_base:0,frame_depth:0,this_id:0,jobs:[],new_target:v.Value.Undefined}; }
fn fault(state:State,failure:c.Failure)->State { return State{..state,status:Status.Fault,failure:Some(failure)}; }
fn push(state:State,value:v.Value)->State { return State{..state,stack:state.stack.concat([value])}; }
fn top(state:State)->v.Value { return state.stack.at_or(length(state.stack)-1,v.Value.Undefined); }
fn pop(state:State,count:u32)->State {
    return if count>length(state.stack) {fault(state,c.Failure.InvalidState)} else {State{..state,stack:state.stack.take(length(state.stack)-count)}};
}
fn throw_value(state:State,value:v.Value)->State {
    let n=length(state.handlers);
    let handler=state.handlers.at_or(n-1,missing_handler());
    return if n==0 {State{..state,status:Status.Thrown,result:value,environment:1,stack:[],references:[],frames:[],jobs:[],this_id:0,new_target:v.Value.Undefined}} else {
        State{..state,pc:handler.pc,environment:handler.environment,
            stack:state.stack.take(handler.stack_base).concat([value]),references:state.references.take(handler.reference_base),
            frames:state.frames.take(handler.frame_depth),handlers:state.handlers.take(n-1),this_id:handler.this_id,jobs:handler.jobs,new_target:handler.new_target}
    };
}
fn failure(state:State,error:c.Failure)->State {
    let allocated=h.error(state.objects,error);
    return if error==c.Failure.Capability || error==c.Failure.InvalidState {fault(state,error)} else {
        throw_value(State{..state,objects:allocated.objects},v.Value.Object(allocated.id))
    };
}
fn evaluation(state:State,value:c.Evaluation)->State {
    return value.failure.fold(fn(error)=>failure(state,error),fn(unit)=>push(state,value.value));
}
fn updated(state:State,update:e.Updated)->State {
    let next=State{..state,environments:update.environments};
    return update.failure.fold(fn(error)=>failure(next,error),fn(unit)=>next);
}
fn start(program:Program)->State {
    return start_profile(program,profiles.Profile.EcmaInitial);
}
fn start_web_strict(program:Program)->State {
    return start_profile(program,profiles.Profile.WebStrict);
}
fn start_profile(program:Program,profile:profiles.Profile)->State {
    let undefined=e.declare(e.root(),0,0,false,true,v.Value.Undefined);
    let nan=e.declare(undefined.environments,0,1,false,true,v.Value.Number(f64_from_bits(9221120237041090560)));
    let infinity=e.declare(nan.environments,0,2,false,true,v.Value.Number(f64_from_bits(9218868437227405312)));
    let realm=intrinsics.for_profile(profile);
    let object=e.declare(infinity.environments,0,3,true,true,v.Value.Object(realm.object));
    let reflect=e.declare(object.environments,0,4,true,true,v.Value.Object(realm.reflect));
    let symbol=if program.version>=6 {e.declare(reflect.environments,0,5,true,true,v.Value.Object(realm.symbol))} else {e.Updated{environments:reflect.environments,failure:None}};
    let map=if program.version>=13 {e.declare(symbol.environments,0,6,true,true,v.Value.Object(realm.collections.map))} else {symbol};
    let set=if program.version>=13 {e.declare(map.environments,0,7,true,true,v.Value.Object(realm.collections.set))} else {map};
    let weak_map=if program.version>=15 {e.declare(set.environments,0,8,true,true,v.Value.Object(realm.weak_collections.map))} else {set};
    let weak_set=if program.version>=15 {e.declare(weak_map.environments,0,9,true,true,v.Value.Object(realm.weak_collections.set))} else {weak_map};
    let module_env=e.create(weak_set.environments,0,true);
    return State{pc:0,environment:module_env.id,environments:module_env.environments,objects:realm.objects,stack:[],references:[],frames:[],handlers:[],
        status:if program.version>=3 && program.version<=15 && length(program.code)>0 {Status.Running} else {Status.Fault},
        result:v.Value.Undefined,failure:if program.version>=3 && program.version<=15 && length(program.code)>0 {None} else {Some(c.Failure.InvalidState)},steps:0,this_id:0,jobs:[],new_target:v.Value.Undefined,this_cells:receivers.root(),symbols:symbols.empty(),iterator_prototypes:realm.iterators,arguments_intrinsics:realm.arguments,collection_intrinsics:realm.collections,weak_store:weak_collections.empty(),weak_intrinsics:realm.weak_collections};
}
fn get_name(state:State,key:u32)->State {
    return e.read(state.environments,state.environment,key).fold(fn(value)=>push(state,value),fn(error)=>failure(state,error));
}
fn primitive_type(state:State,kind:u32)->State {
    if kind==0 {return push(state,v.Value.Text([117,110,100,101,102,105,110,101,100]));}
    if kind==2 {return push(state,v.Value.Text([98,111,111,108,101,97,110]));}
    if kind==3 {return push(state,v.Value.Text([110,117,109,98,101,114]));}
    if kind==4 {return push(state,v.Value.Text([98,105,103,105,110,116]));}
    if kind==5 {return push(state,v.Value.Text([115,116,114,105,110,103]));}
    if kind==6 {return push(state,v.Value.Text([115,121,109,98,111,108]));}
    return push(state,v.Value.Text([111,98,106,101,99,116]));
}
fn type_of(state:State,value:v.Value)->State {
    if v.kind(value)!=7 {return primitive_type(state,v.kind(value));}
    return match value {
        v.Value.Object(id)=>h.object(state.objects,id).fold(fn(object)=>push(state,v.Value.Text(
            if object.call.fold(fn(closure)=>true,fn(unit)=>false) {[102,117,110,99,116,105,111,110]} else {[111,98,106,101,99,116]})),fn(error)=>failure(state,error)),
        v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>push(state,v.Value.Text([111,98,106,101,99,116])),
        v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),v.Value.Number(n)=>fault(state,c.Failure.InvalidState),
        v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),
    };
}
fn type_of_name(state:State,key:u32)->State {
    return e.resolve(state.environments,state.environment,key).fold(fn(reference)=>
        e.get(state.environments,reference).fold(fn(value)=>type_of(state,value),fn(error)=>failure(state,error)),
        fn(error)=>if error==c.Failure.Reference {type_of(state,v.Value.Undefined)} else {failure(state,error)});
}
fn prepare(state:State,key:u32)->State {
    return e.resolve(state.environments,state.environment,key).fold(
        fn(reference)=>State{..state,references:state.references.concat([w.Reference.Binding(reference)])},
        fn(error)=>if error==c.Failure.Reference {State{..state,references:state.references.concat([w.Reference.Unresolvable(key)])}} else {failure(state,error)});
}
fn reference_value(program:Program,state:State,reference:w.Reference)->State {
    return match reference {
        w.Reference.Binding(binding) => e.get(state.environments,binding).fold(fn(value)=>push(state,value),fn(error)=>failure(state,error)),
        w.Reference.Unresolvable(key) => failure(state,c.Failure.Reference),
        w.Reference.Property(property) => read_property(program,state,property.base,property.key),
        w.Reference.Super(property) => super_property(program,state,property,v.Value.Undefined,false),
    };
}
fn read_reference(program:Program,state:State)->State {
    return if length(state.references)==0 {fault(state,c.Failure.InvalidState)} else {
        reference_value(program,state,state.references.at_or(length(state.references)-1,w.Reference.Unresolvable(0)))
    };
}
fn put_reference(program:Program,state:State,reference:w.Reference,value:v.Value)->State {
    return match reference {
        w.Reference.Binding(binding) => updated(state,e.set(state.environments,binding,value)),
        w.Reference.Unresolvable(key) => failure(state,c.Failure.Reference),
        w.Reference.Property(property) => write_property(program,state,property.base,property.key,value),
        w.Reference.Super(property) => super_property(program,state,property,value,true),
    };
}
fn put(program:Program,state:State)->State {
    let n=length(state.references);
    let reference=state.references.at_or(n-1,w.Reference.Unresolvable(0));
    return if n==0 || length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {
        put_reference(program,State{..state,references:state.references.take(n-1)},reference,top(state))
    };
}
fn initialize(state:State,key:u32)->State {
    return e.resolve(state.environments,state.environment,key).fold(
        fn(reference)=>updated(pop(state,1),e.initialize(state.environments,reference,top(state))),
        fn(error)=>failure(state,error));
}
fn initialize_prepared(state:State)->State {
    let n=length(state.references);
    if n==0 || length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let next=State{..pop(state,1),references:state.references.take(n-1)};
    return match state.references.at_or(n-1,w.Reference.Unresolvable(0)) {
        w.Reference.Binding(binding)=>updated(next,e.initialize(state.environments,binding,top(state))),
        w.Reference.Unresolvable(key)=>failure(next,c.Failure.Reference),
        w.Reference.Property(property)=>fault(next,c.Failure.InvalidState),
        w.Reference.Super(property)=>fault(next,c.Failure.InvalidState),
    };
}
fn enter(state:State,function_scope:Bool)->State {
    let created=e.create(state.environments,state.environment,function_scope);
    return State{..state,environment:created.id,environments:created.environments};
}
fn leave(state:State)->State {
    let environment=state.environments.at_or(state.environment,e.empty());
    return environment.parent.fold(fn(parent)=>State{..state,environment:parent},fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn clone_environment(state:State)->State {
    let current=state.environments.at_or(state.environment,e.empty());
    return if state.environment>=length(state.environments) {fault(state,c.Failure.InvalidState)} else {
        State{..state,environment:length(state.environments),environments:state.environments.concat([current])}
    };
}
fn declare(state:State,key:u32,mutable:Bool)->State {
    return updated(state,e.declare(state.environments,state.environment,key,mutable,false,v.Value.Undefined));
}
fn closure_allocated(program:Program,state:State,index:u32,self_name:u32)->State {
    let info=program.functions.at_or(index,missing_function());
    let allocated=h.function(state.objects,index,state.environment,info.name,info.arity,info.arrow,info.constructable,state.this_id,state.new_target);
    let next=State{..state,objects:allocated.objects};
    let value=v.Value.Object(allocated.id);
    return if self_name==0 {push(next,value)} else {
        push(leave(updated(next,e.initialize(next.environments,e.Reference{environment:next.environment,slot:0},value))),value)
    };
}
fn make_closure(program:Program,state:State,index:u32,self_name:u32)->State {
    let nested=if self_name==0 {state} else {enter(state,false)};
    let declared=if self_name==0 {nested} else {declare(nested,self_name-1,false)};
    return if index>=length(program.functions) {fault(state,c.Failure.InvalidState)} else {
        if declared.status!=Status.Running {declared} else {closure_allocated(program,declared,index,self_name)}
    };
}
fn bind_parameter(info:Function,arguments:List<v.Value>,state:Parameters)->Parameters {
    let update=e.declare(state.state.environments,state.state.environment,info.parameters.at_or(state.index,0),true,!info.parameter_code,
        if info.parameter_code {v.Value.Undefined} else {arguments.at_or(state.index,v.Value.Undefined)});
    return Parameters{state:updated(state.state,update),index:state.index+1};
}
fn call_closure(program:Program,state:State,closure:h.Closure,receiver:v.Value,arguments:List<v.Value>)->State {
    if closure.class_constructor {return failure(state,c.Failure.Type);}
    if closure.function>=4294967178 {return schedule(state,[w.Job{..w.job(27,receiver,v.Value.Undefined,closure.function,0),arguments:arguments}]);}
    return call_closure_context(program,state,closure,receiver,arguments,v.Value.Undefined,None,false);
}
fn call_closure_context(program:Program,state:State,closure:h.Closure,receiver:v.Value,arguments:List<v.Value>,new_target:v.Value,constructed:Option<v.Value>,derived:Bool)->State {
    let info=program.functions.at_or(closure.function,missing_function());
    let created=e.create(state.environments,closure.environment,true);
    let frame=Frame{pc:state.pc,environment:state.environment,stack_base:length(state.stack),reference_base:length(state.references),handler_base:length(state.handlers),this_id:state.this_id,jobs:state.jobs,new_target:state.new_target,constructed:constructed,derived:derived,arguments:arguments};
    let cell=receivers.create(state.this_cells,if derived {None} else {Some(receiver)},v.Value.Object(closure.object),closure.home,arguments);
    let initial=State{..state,pc:info.entry,environment:created.id,environments:created.environments,frames:state.frames.concat([frame]),jobs:[],this_id:closure.lexical_this.fold(fn(id)=>id,fn(unit)=>cell.id),this_cells:if closure.lexical_this.fold(fn(id)=>true,fn(unit)=>false) {state.this_cells} else {cell.cells},new_target:closure.lexical_new_target.fold(fn(value)=>value,fn(unit)=>new_target)};
    let bound=repeat_until(length(info.parameters),Parameters{state:initial,index:0},fn(state)=>state.state.status!=Status.Running,
        fn(index)=>fn(state)=>bind_parameter(info,arguments,state));
    return if closure.function>=length(program.functions) || info.entry>=length(program.code) {fault(state,c.Failure.InvalidState)} else {bound.state};
}
fn call_object(program:Program,state:State,id:u64,receiver:v.Value,arguments:List<v.Value>)->State {
    return h.object(state.objects,id).fold(
        fn(object)=>object.bound.fold(fn(bound)=>bound_call(program,state,bound,arguments),fn(unit)=>object.call.fold(fn(closure)=>call_closure(program,state,closure,receiver,arguments),fn(unit)=>failure(state,c.Failure.Type))),
        fn(error)=>failure(state,error));
}
fn call_dispatch(program:Program,state:State,callee:v.Value,receiver:v.Value,arguments:List<v.Value>)->State {
    // Materialize the tag projection before entering a JS call. Keeping the
    // call inside Value's enum match retains its decision-tree evaluator
    // frames for the whole call setup; the projection has no side effects.
    let identity=h.identity(callee);
    if identity==None {return failure(state,c.Failure.Type);}
    let id:u64=identity.fold(fn(id)=>id,fn(unit)=>0);
    return call_object(program,state,id,receiver,arguments);
}

fn call_value(program:Program,state:State,callee:v.Value,receiver:v.Value,arguments:List<v.Value>)->State {
    return schedule(state,[w.Job{..w.job(25,callee,receiver,0,0),arguments:arguments}]);
}
// Generic library-driver boundary. These helpers expose/consume only the next
// ordinary call job; no library name, host behavior or VM state field is added.
record Call { callee:v.Value, receiver:v.Value, arguments:List<v.Value>, }
fn pending_call(state:State)->Option<Call> {
    let job=state.jobs.at_or(0,w.job(0,v.Value.Undefined,v.Value.Undefined,0,0));
    return if state.status==Status.Running && length(state.jobs)>0 && job.operation==25 {
        Some(Call{callee:job.left,receiver:job.right,arguments:job.arguments})
    } else {None};
}
fn consume_call(state:State)->Result<State,c.Failure> {
    return pending_call(state).fold(fn(call)=>Ok(State{..state,jobs:state.jobs.drop(1),steps:state.steps+1}),fn(unit)=>Err(c.Failure.InvalidState));
}
fn call(program:Program,state:State,count:u32)->State {
    let n=length(state.stack);
    let base=if count<n {n-count-1} else {0};
    let callee=state.stack.at_or(base,v.Value.Undefined);
    let arguments=state.stack.drop(base+1);
    return if count>=n {fault(state,c.Failure.InvalidState)} else {
        call_value(program,State{..state,stack:state.stack.take(base)},callee,v.Value.Undefined,arguments)
    };
}
fn returned(state:State,value:v.Value)->State {
    let n=length(state.frames);
    let frame=state.frames.at_or(n-1,missing_frame());
    let next=State{..state,pc:frame.pc,environment:frame.environment,stack:state.stack.take(frame.stack_base),
        references:state.references.take(frame.reference_base),handlers:state.handlers.take(frame.handler_base),frames:state.frames.take(n-1),this_id:frame.this_id,jobs:frame.jobs,new_target:frame.new_target};
    return if n==0 {fault(state,c.Failure.InvalidState)} else {
        if frame.derived {
            if v.kind(value)==7 {push(next,value)} else {if v.kind(value)!=0 {failure(next,c.Failure.Type)} else {
                receivers.get(state.this_cells,state.this_id).fold(fn(instance)=>push(next,instance),fn(error)=>failure(next,error))
            }}
        } else {push(next,frame.constructed.fold(fn(instance)=>if v.kind(value)==7 {value} else {instance},fn(unit)=>value))}
    };
}
fn handle(state:State,pc:u32)->State {
    let handler=Handler{pc:pc,environment:state.environment,stack_base:length(state.stack),reference_base:length(state.references),frame_depth:length(state.frames),this_id:state.this_id,jobs:state.jobs,new_target:state.new_target};
    return State{..state,handlers:state.handlers.concat([handler])};
}
fn drop_handler(state:State)->State {
    return if length(state.handlers)==0 {fault(state,c.Failure.InvalidState)} else {State{..state,handlers:state.handlers.take(length(state.handlers)-1)}};
}
fn update(program:Program,state:State,increment:Bool,postfix:Bool)->State {
    let n=length(state.references);
    let reference=state.references.at_or(n-1,w.Reference.Unresolvable(0));
    let next=State{..state,references:state.references.take(n-1)};
    let job=w.Job{..w.job(20,v.Value.Undefined,v.Value.Undefined,if increment {1} else {0},if postfix {1} else {0}),reference:reference};
    return if n==0 {fault(state,c.Failure.InvalidState)} else {reference_value(program,schedule(next,[job]),reference)};
}
fn instruction_low(program:Program,state:State,code:Instruction)->State {
    if code.operation==0 {return push(state,code.value);}
    if code.operation==1 {return get_name(state,code.a);}
    if code.operation==2 {return prepare(state,code.a);}
    if code.operation==3 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {initialize(state,code.a)};}
    if code.operation==4 {return put(program,state);}
    if code.operation==5 {return pop(state,1);}
    if code.operation==6 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {push(state,top(state))};}
    if code.operation==7 {return read_reference(program,state);}
    if code.operation==8 {return if length(state.references)==0 {fault(state,c.Failure.InvalidState)} else {State{..state,references:state.references.take(length(state.references)-1)}};}
    if code.operation==9 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {
        if code.a==5 {type_of(pop(state,1),top(state))} else {unary(program,pop(state,1),code.a,top(state))}};}
    return fault(state,c.Failure.InvalidState);
}
fn instruction_middle(program:Program,state:State,code:Instruction)->State {
    if code.operation==10 {return if length(state.stack)<2 {fault(state,c.Failure.InvalidState)} else {
        binary(program,pop(state,2),code.a,state.stack.at_or(length(state.stack)-2,v.Value.Undefined),top(state))};}
    if code.operation==11 {return State{..state,pc:code.a};}
    if code.operation==12 {return State{..pop(state,1),pc:if v.truthy(top(state)) {state.pc} else {code.a}};}
    if code.operation==13 {return State{..pop(state,1),pc:if v.truthy(top(state)) {code.a} else {state.pc}};}
    if code.operation==14 {return State{..pop(state,1),pc:if v.kind(top(state))<=1 {state.pc} else {code.a}};}
    if code.operation==15 {return enter(state,code.a!=0);}
    if code.operation==16 {return leave(state);}
    if code.operation==17 {return declare(state,code.a,code.b!=0);}
    if code.operation==18 {return updated(state,e.declare_var(state.environments,state.environment,code.a));}
    if code.operation==19 {return make_closure(program,state,code.a,code.b);}
    return fault(state,c.Failure.InvalidState);
}
fn instruction_high(program:Program,state:State,code:Instruction)->State {
    if code.operation==20 {return call(program,state,code.a);}
    if code.operation==21 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {returned(pop(state,1),top(state))};}
    if code.operation==22 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {throw_value(pop(state,1),top(state))};}
    if code.operation==23 {return handle(state,code.a);}
    if code.operation==24 {return drop_handler(state);}
    if code.operation==25 {return update(program,state,code.a!=0,code.b!=0);}
    if code.operation==26 {return State{..state,status:Status.Done,result:if length(state.stack)==0 {v.Value.Undefined} else {top(state)}};}
    if code.operation==27 {return type_of_name(state,code.a);}
    if code.operation==28 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {string_conversion(program,pop(state,1),top(state))};}
    if code.operation==29 {return clone_environment(state);}
    return fault(state,c.Failure.Capability);
}
fn instruction(program:Program,state:State,code:Instruction)->State {
    if code.operation<10 {return instruction_low(program,state,code);}
    if code.operation<20 {return instruction_middle(program,state,code);}
    if code.operation<30 {return instruction_high(program,state,code);}
    return instruction_property(program,state,code);
}
fn step(program:Program,state:State)->State {
    if state.status==Status.Running && length(state.jobs)>0 {return work(program,State{..state,steps:state.steps+1});}
    let code=program.code.at_or(state.pc,missing_instruction());
    return if state.status!=Status.Running {state} else {
        if state.pc>=length(program.code) {fault(state,c.Failure.InvalidState)} else {
            instruction(program,State{..state,pc:state.pc+1,steps:state.steps+1},code)
        }
    };
}
fn advance(program:Program,state:State,budget:u32)->State {
    return repeat_until(budget,state,fn(state)=>state.status!=Status.Running,fn(index)=>fn(state)=>step(program,state));
}
fn invoke(program:Program,state:State,key:u32,arguments:List<v.Value>)->State {
    return invoke_at(program,state,1,key,arguments);
}
fn invoke_at(program:Program,state:State,environment:u32,key:u32,arguments:List<v.Value>)->State {
    let next=State{..state,status:Status.Running,failure:None,environment:environment,pc:4294967295,stack:[],references:[],frames:[],handlers:[],result:v.Value.Undefined,this_id:0,jobs:[w.job(24,v.Value.Undefined,v.Value.Undefined,0,0)],new_target:v.Value.Undefined};
    return if state.status!=Status.Done && state.status!=Status.Thrown {fault(state,c.Failure.InvalidState)} else {
        e.read(next.environments,environment,key).fold(fn(callee)=>call_value(program,next,callee,v.Value.Undefined,arguments),fn(error)=>failure(next,error))
    };
}

record WireValue { kind:u32, number:f64, boolean:Bool, integer:Int, text:List<u32>, identity:u64, }
record Observation { status:u32, value:WireValue, failure:u32, steps:Int, }
fn wire(value:v.Value)->WireValue {
    let empty=WireValue{kind:v.kind(value),number:0f64,boolean:false,integer:0,text:[],identity:0};
    return match value {
        v.Value.Undefined => empty, v.Value.Null => empty,
        v.Value.Boolean(b) => WireValue{..empty,boolean:b}, v.Value.Number(n) => WireValue{..empty,number:n},
        v.Value.BigInteger(n) => WireValue{..empty,integer:n}, v.Value.Text(s) => WireValue{..empty,text:s},
        v.Value.Symbol(id) => WireValue{..empty,identity:id}, v.Value.Object(id) => WireValue{..empty,identity:id},
    };
}
fn failure_code(failure:c.Failure)->u32 {
    return match failure {c.Failure.Reference=>1,c.Failure.Type=>2,c.Failure.Range=>3,c.Failure.Syntax=>4,c.Failure.Capability=>5,c.Failure.InvalidState=>6};
}
fn observe(state:State)->Observation {
    return Observation{status:match state.status {Status.Running=>0,Status.Done=>1,Status.Thrown=>2,Status.Fault=>3},
        value:wire(state.result),failure:state.failure.fold(fn(error)=>failure_code(error),fn(unit)=>0),steps:state.steps};
}

// Work operations: 0 key conversion, 1/2/3 read/write/delete key,
// 4/5 exotic ToPrimitive, 6/7 ordinary ToPrimitive, 8/9 binary, 10 unary,
// 11 method receiver, 12 setter return, 15 brand, 16 own descriptor, 17 in,
// 20/21/22 update, 24 external invocation completion.
fn schedule(state:State,jobs:List<w.Job>)->State {return State{..state,jobs:jobs.concat(state.jobs)};}
fn mutation(state:State,update:h.Mutation)->State {
    let next=State{..state,objects:update.objects};
    return update.failure.fold(fn(error)=>failure(next,error),fn(unit)=>next);
}
fn callable(state:State,value:v.Value)->Bool {
    return match value {
        v.Value.Object(id)=>h.object(state.objects,id).fold(fn(value)=>value.call.fold(fn(closure)=>true,fn(unit)=>false),fn(error)=>false),
        v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(b)=>false,v.Value.Number(n)=>false,v.Value.BigInteger(n)=>false,v.Value.Text(s)=>false,v.Value.Symbol(id)=>false,
    };
}
fn read_descriptor(program:Program,state:State,base:v.Value,found:Option<h.Property>)->State {
    return found.fold(fn(item)=>if item.reserved {fault(state,c.Failure.Capability)} else {
        if item.accessor {
            if v.kind(item.getter)==0 {push(state,v.Value.Undefined)} else {call_value(program,state,item.getter,base,[])}
        } else {item.live.fold(fn(reference)=>e.get_direct(state.environments,reference).fold(fn(value)=>push(state,value),fn(error)=>failure(state,error)),fn(unit)=>push(state,item.value))}
    },fn(unit)=>push(state,v.Value.Undefined));
}
fn read_resolved(program:Program,state:State,base:v.Value,key:h.Key)->State {
    let raw=match key {h.Key.Text(s)=>v.Value.Text(s),h.Key.Symbol(id)=>v.Value.Symbol(id)};
    return schedule(state,[w.job(54,base,raw,0,0)]);
}
fn read_ready(program:Program,state:State,base:v.Value,raw:v.Value)->State {
    return h.primitive_key(raw).fold(fn(key)=>h.descriptor(state.objects,base,key).fold(
        fn(found)=>read_descriptor(program,state,base,found),fn(error)=>failure(state,error)),fn(error)=>failure(state,error));
}
fn primitive(program:Program,state:State,value:v.Value,hint:u32)->State {
    return if v.kind(value)!=7 {push(state,value)} else {
        schedule(state,[w.job(26,value,v.Value.Symbol(0),0,0),w.job(4,value,v.Value.Undefined,hint,0)])
    };
}
fn key(program:Program,state:State,value:v.Value)->State {
    return primitive(program,schedule(state,[w.job(0,v.Value.Undefined,v.Value.Undefined,0,0)]),value,2);
}
fn key_primitive(state:State,value:v.Value)->State {
    return if v.kind(value)==6 {push(state,value)} else {to_text_value(state,value)};
}
fn ordinary_primitive(program:Program,state:State,base:v.Value,hint:u32,attempt:u32)->State {
    let name:List<u32>=if (hint==2 && attempt==0) || (hint!=2 && attempt==1) {[116,111,83,116,114,105,110,103]} else {[118,97,108,117,101,79,102]};
    return if attempt>=2 {failure(state,c.Failure.Type)} else {
        schedule(state,[w.job(26,base,v.Value.Text(name),0,0),w.job(6,base,v.Value.Undefined,hint,attempt)])
    };
}
fn exotic_method(program:Program,state:State,job:w.Job,method:v.Value)->State {
    if v.kind(method)<=1 {return ordinary_primitive(program,state,job.left,job.a,0);}
    let hint:List<u32>=if job.a==2 {[115,116,114,105,110,103]} else {if job.a==1 {[110,117,109,98,101,114]} else {[100,101,102,97,117,108,116]}};
    return if callable(state,method) {call_value(program,schedule(state,[w.job(5,v.Value.Undefined,v.Value.Undefined,0,0)]),method,job.left,[v.Value.Text(hint)])} else {failure(state,c.Failure.Type)};
}
fn ordinary_method(program:Program,state:State,job:w.Job,method:v.Value)->State {
    return if callable(state,method) {
        call_value(program,schedule(state,[w.job(7,job.left,v.Value.Undefined,job.a,job.b)]),method,job.left,[])
    } else {ordinary_primitive(program,state,job.left,job.a,job.b+1)};
}
fn read_property(program:Program,state:State,base:v.Value,raw:v.Value)->State {
    return if v.kind(base)<=1 {failure(state,c.Failure.Type)} else {key(program,schedule(state,[w.job(1,base,v.Value.Undefined,0,0)]),raw)};
}
fn write_property(program:Program,state:State,base:v.Value,raw:v.Value,value:v.Value)->State {
    return if v.kind(base)<=1 {failure(state,c.Failure.Type)} else {key(program,schedule(state,[w.job(2,base,value,0,0)]),raw)};
}
fn write_data(program:Program,state:State,base:v.Value,key:h.Key,value:v.Value)->State {
    if h.is_array(state.objects,base) && h.named(key,[108,101,110,103,116,104]) {
        return primitive(program,schedule(state,[w.job(28,base,value,0,0)]),value,1);
    }
    return write_data_primitive(state,base,key,value);
}
fn write_data_primitive(state:State,base:v.Value,key:h.Key,value:v.Value)->State {
    return match base {
        v.Value.Object(id)=>mutation(state,h.write(state.objects,id,key,value)),v.Value.Undefined=>failure(state,c.Failure.Type),v.Value.Null=>failure(state,c.Failure.Type),
        v.Value.Boolean(b)=>failure(state,c.Failure.Type),v.Value.Number(n)=>failure(state,c.Failure.Type),v.Value.BigInteger(n)=>failure(state,c.Failure.Type),v.Value.Text(s)=>failure(state,c.Failure.Type),v.Value.Symbol(id)=>failure(state,c.Failure.Type),
    };
}
fn write_descriptor(program:Program,state:State,base:v.Value,key:h.Key,value:v.Value,item:h.Property)->State {
    if item.reserved {return fault(state,c.Failure.Capability);}
    if item.accessor {return if v.kind(item.setter)==0 {failure(state,c.Failure.Type)} else {
        call_value(program,schedule(state,[w.job(12,v.Value.Undefined,v.Value.Undefined,0,0)]),item.setter,base,[value])
    };}
    return if item.writable {write_data(program,state,base,key,value)} else {failure(state,c.Failure.Type)};
}
fn write_resolved(program:Program,state:State,base:v.Value,key:h.Key,value:v.Value)->State {
    return h.set_descriptor(state.objects,base,key).fold(fn(found)=>found.fold(fn(item)=>write_descriptor(program,state,base,key,value,item),
        fn(unit)=>write_data(program,state,base,key,value)),fn(error)=>failure(state,error));
}
fn delete_resolved(state:State,base:v.Value,key:h.Key)->State {
    return match base {
        v.Value.Object(id)=>delete_mutation(state,h.erase(state.objects,id,key)),
        v.Value.Text(s)=>h.string_own(s,key).fold(fn(item)=>failure(state,c.Failure.Type),fn(unit)=>push(state,v.Value.Boolean(true))),
        v.Value.Boolean(b)=>push(state,v.Value.Boolean(true)),v.Value.Number(n)=>push(state,v.Value.Boolean(true)),
        v.Value.BigInteger(n)=>push(state,v.Value.Boolean(true)),v.Value.Symbol(id)=>push(state,v.Value.Boolean(true)),
        v.Value.Undefined=>failure(state,c.Failure.Type),v.Value.Null=>failure(state,c.Failure.Type),
    };
}
fn delete_mutation(state:State,update:h.Mutation)->State {
    let next=State{..state,objects:update.objects};
    return update.failure.fold(fn(error)=>failure(next,error),fn(unit)=>push(next,v.Value.Boolean(true)));
}
fn unary(program:Program,state:State,operation:u32,value:v.Value)->State {
    if operation==1 || operation==6 {return evaluation(state,operations.unary(operation,value));}
    return primitive(program,schedule(state,[w.job(10,v.Value.Undefined,v.Value.Undefined,operation,0)]),value,1);
}
fn binary(program:Program,state:State,operation:u32,left:v.Value,right:v.Value)->State {
    if operation==22 || operation==23 {return abstract_equality(program,state,operation,left,right);}
    if operation==7 || operation==8 {return evaluation(state,operations.binary(operation,left,right));}
    if operation==21 {return if v.kind(right)!=7 {failure(state,c.Failure.Type)} else {key(program,schedule(state,[w.job(17,right,v.Value.Undefined,0,0)]),left)};}
    return primitive(program,schedule(state,[w.job(8,right,v.Value.Undefined,operation,0)]),left,if operation==1 {0} else {1});
}
fn prepare_property(state:State)->State {
    let n=length(state.stack);
    let base=state.stack.at_or(n-2,v.Value.Undefined);
    let reference=w.Reference.Property(w.PropertyReference{base:base,key:top(state)});
    return if n<2 {fault(state,c.Failure.InvalidState)} else {State{..pop(state,2),references:state.references.concat([reference])}};
}
fn receiver(reference:w.Reference)->v.Value {
    return match reference {w.Reference.Property(property)=>property.base,w.Reference.Super(property)=>property.receiver,w.Reference.Binding(binding)=>v.Value.Undefined,w.Reference.Unresolvable(key)=>v.Value.Undefined};
}
fn method(program:Program,state:State)->State {
    let n=length(state.references);
    let reference=state.references.at_or(n-1,w.Reference.Unresolvable(0));
    let next=State{..state,references:state.references.take(n-1)};
    return if n==0 {fault(state,c.Failure.InvalidState)} else {
        reference_value(program,schedule(next,[w.job(11,receiver(reference),v.Value.Undefined,0,0)]),reference)
    };
}
fn call_method(program:Program,state:State,count:u32)->State {
    let n=length(state.stack);
    let base=if count+1<n {n-count-2} else {0};
    let callee=state.stack.at_or(base,v.Value.Undefined);
    let receiver=state.stack.at_or(base+1,v.Value.Undefined);
    return if count+1>=n {fault(state,c.Failure.InvalidState)} else {call_value(program,State{..state,stack:state.stack.take(base)},callee,receiver,state.stack.drop(base+2))};
}
fn allocated(state:State,value:h.Allocated)->State {return push(State{..state,objects:value.objects},v.Value.Object(value.id));}
fn define_literal_at(state:State,id:u64,key:h.Key,value:v.Value,kind:u32)->State {
    let old:Option<h.Property>=h.object(state.objects,id).fold(fn(object)=>h.own(object.properties,key),fn(error)=>None);
    let previous=old.fold(fn(item)=>if item.accessor {item} else {h.accessor(key,v.Value.Undefined,v.Value.Undefined)},fn(unit)=>h.accessor(key,v.Value.Undefined,v.Value.Undefined));
    let item=if kind==0 {h.data(key,value,true,true,true)} else {
        if kind==1 {h.Property{..previous,getter:value}} else {h.Property{..previous,setter:value}}
    };
    return if kind==3 {mutation(state,h.literal_prototype(state.objects,id,value))} else {mutation(state,h.define(state.objects,id,item))};
}
fn key_is_text(key:h.Key)->Bool {return match key {h.Key.Text(s)=>true,h.Key.Symbol(id)=>false};}
fn infer_name(state:State,value:v.Value,key:h.Key,kind:u32)->State {
    let prefix:List<u32>=if kind==1 {[103,101,116,32]} else {if kind==2 {[115,101,116,32]} else {[]}};
    return match value {
        v.Value.Object(id)=>function_key_name(state,key).fold(fn(name)=>
            mutation(state,h.define(state.objects,id,h.property([110,97,109,101],v.Value.Text(prefix.concat(name)),false,false,true))),fn(error)=>failure(state,error)),
        v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>fault(state,c.Failure.InvalidState),v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),
        v.Value.Number(n)=>fault(state,c.Failure.InvalidState),v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),
    };
}
fn function_key_name(state:State,key:h.Key)->Result<List<u32>,c.Failure> {
    return match key {h.Key.Text(name)=>Ok(name),h.Key.Symbol(id)=>symbols.function_name(state.symbols,id)};
}
fn define_literal(state:State,kind:u32,flags:u32)->State {
    let n=length(state.stack);
    let base=state.stack.at_or(n-3,v.Value.Undefined);
    let raw=state.stack.at_or(n-2,v.Value.Undefined);
    let value=top(state);
    return if n<3 {fault(state,c.Failure.InvalidState)} else {
        h.primitive_key(raw).fold(fn(key)=>define_literal_base(literal_home(if rem_or(flags,2,0)==1 {infer_name(pop(state,3),value,key,kind)} else {pop(state,3)},value,base,flags>=2),base,key,value,kind),fn(error)=>failure(state,error))
    };
}
fn define_literal_base(state:State,base:v.Value,key:h.Key,value:v.Value,kind:u32)->State {
    if state.status!=Status.Running {return state;}
    return match base {
        v.Value.Object(id)=>define_literal_at(state,id,key,value,kind),v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>fault(state,c.Failure.InvalidState),
        v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),v.Value.Number(n)=>fault(state,c.Failure.InvalidState),v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),
    };
}
fn native_value_of(state:State,value:v.Value)->State {
    if v.kind(value)<=1 {return failure(state,c.Failure.Type);}
    return if v.kind(value)==7 {push(state,value)} else {allocated(state,h.allocate(state.objects,h.Object{..h.empty(),prototype:Some(h.prototype_for(value)),boxed:Some(value)}))};
}
fn builtin_brand(state:State,value:v.Value)->List<u32> {
    return match value {
        v.Value.Undefined=>[85,110,100,101,102,105,110,101,100],v.Value.Null=>[78,117,108,108],
        v.Value.Boolean(b)=>[66,111,111,108,101,97,110],v.Value.Number(n)=>[78,117,109,98,101,114],v.Value.Text(s)=>[83,116,114,105,110,103],
        v.Value.BigInteger(n)=>[66,105,103,73,110,116],v.Value.Symbol(id)=>[79,98,106,101,99,116],
        v.Value.Object(id)=>h.object(state.objects,id).fold(fn(object)=>object.boxed.fold(fn(value)=>builtin_primitive_brand(value),fn(unit)=>builtin_object_brand(object)),fn(error)=>[]),
    };
}
fn builtin_object_brand(object:h.Object)->List<u32> {
    if object.array_exotic {return [65,114,114,97,121];}
    if object.arguments_object {return [65,114,103,117,109,101,110,116,115];}
    if object.error {return [69,114,114,111,114];}
    return if object.call.fold(fn(closure)=>true,fn(unit)=>false) {[70,117,110,99,116,105,111,110]} else {[79,98,106,101,99,116]};
}
fn builtin_primitive_brand(value:v.Value)->List<u32> {
    return match value {
        v.Value.Boolean(b)=>[66,111,111,108,101,97,110],v.Value.Number(n)=>[78,117,109,98,101,114],v.Value.Text(s)=>[83,116,114,105,110,103],v.Value.BigInteger(n)=>[66,105,103,73,110,116],v.Value.Symbol(id)=>[79,98,106,101,99,116],
        v.Value.Undefined=>[79,98,106,101,99,116],v.Value.Null=>[79,98,106,101,99,116],v.Value.Object(id)=>[79,98,106,101,99,116],
    };
}
fn branded(state:State,brand:v.Value,tag:v.Value)->State {
    let name=if v.kind(tag)==5 {operations.text_value(tag)} else {operations.text_value(brand)};
    let prefix:List<u32>=[91,111,98,106,101,99,116,32];
    return push(state,v.Value.Text(prefix.concat(name).concat([93])));
}
fn native_to_string(program:Program,state:State,receiver:v.Value)->State {
    let brand=v.Value.Text(builtin_brand(state,receiver));
    return if v.kind(receiver)<=1 {branded(state,brand,v.Value.Undefined)} else {
        schedule(state,[w.job(26,receiver,v.Value.Symbol(1),0,0),w.job(15,brand,v.Value.Undefined,0,0)])
    };
}
fn native_own(program:Program,state:State,receiver:v.Value,value:v.Value,enumerable:Bool)->State {
    return key(program,schedule(state,[w.job(16,receiver,v.Value.Undefined,if enumerable {1} else {0},0)]),value);
}
fn native_is_prototype(state:State,receiver:v.Value,value:v.Value)->State {
    if v.kind(value)!=7 {return push(state,v.Value.Boolean(false));}
    if v.kind(receiver)<=1 {return failure(state,c.Failure.Type);}
    return match receiver {
        v.Value.Object(id)=>native_prototype_object(state,id,value),v.Value.Boolean(b)=>push(state,v.Value.Boolean(false)),v.Value.Number(n)=>push(state,v.Value.Boolean(false)),
        v.Value.Text(s)=>push(state,v.Value.Boolean(false)),v.Value.BigInteger(n)=>push(state,v.Value.Boolean(false)),v.Value.Symbol(id)=>push(state,v.Value.Boolean(false)),
        v.Value.Null=>failure(state,c.Failure.Type),v.Value.Undefined=>failure(state,c.Failure.Type),
    };
}
fn native_prototype_object(state:State,id:u64,value:v.Value)->State {
    return match value {
        v.Value.Object(other)=>h.is_prototype(state.objects,id,other).fold(fn(found)=>push(state,v.Value.Boolean(found)),fn(error)=>failure(state,error)),
        v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>fault(state,c.Failure.InvalidState),v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),
        v.Value.Number(n)=>fault(state,c.Failure.InvalidState),v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),
    };
}
fn native_call(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>)->State {
    if code>=4294967178 && code<=4294967188 {return weak_native(program,state,code,receiver,arguments);}
    if code==4294967196 {return ordinary_has_instance(program,state,receiver,arguments.at_or(0,v.Value.Undefined));}
    if code>=4294967189 && code<=4294967195 {return set_operation_start(program,state,4294967195-code,receiver,arguments.at_or(0,v.Value.Undefined));}
    if code>=4294967197 && code<=4294967199 {return map_extra_native(program,state,code,receiver,arguments);}
    if code>=4294967200 && code<=4294967223 {return collection_native(program,state,code,receiver,arguments);}
    return native_call_legacy(program,state,code,receiver,arguments);
}
fn native_call_legacy(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>)->State {
    if code>=4294967225 && code<=4294967231 {return iterator_native(program,state,code,receiver);}
    if code>=4294967232 && code<=4294967238 {return symbol_native(program,state,code,receiver,arguments);}
    if code==4294967240 {return bound_native(program,state,receiver,arguments);}
    if code==4294967241 {return function_apply(program,state,receiver,arguments);}
    if code==4294967243 || code==4294967242 {return call_list_native(program,state,code,arguments);}
    if code>=4294967244 && code<=4294967248 {return prototype_native(program,state,code,receiver,arguments);}
    if code>=4294967251 && code<=4294967259 {return aggregate_native(state,code,arguments);}
    if code==4294967250 {return native_value_of(schedule(state,[w.job(74,v.Value.Undefined,v.Value.Undefined,4294967277,0)]),receiver);}
    if code==4294967249 {return legacy_set_prototype(state,receiver,arguments.at_or(0,v.Value.Undefined));}
    if code>=4294967260 && code<=4294967283 {return reflection_native(program,state,code,arguments);}
    if code==4294967295 {return push(state,v.Value.Undefined);}
    if code==4294967294 {return call_value(program,state,receiver,arguments.at_or(0,v.Value.Undefined),arguments.drop(1));}
    if code==4294967293 {return native_value_of(state,receiver);}
    if code==4294967292 {return native_to_string(program,state,receiver);}
    if code==4294967291 {return native_own(program,state,receiver,arguments.at_or(0,v.Value.Undefined),false);}
    if code==4294967290 {return native_own(program,state,receiver,arguments.at_or(0,v.Value.Undefined),true);}
    if code==4294967289 || code==4294967224 {return failure(state,c.Failure.Type);}
    if code==4294967288 {return native_is_prototype(state,receiver,arguments.at_or(0,v.Value.Undefined));}
    if code==4294967287 || code==4294967286 || code==4294967285 {
        let mode:u32=if code==4294967287 {0} else {if code==4294967286 {1} else {2}};
        return native_value_of(schedule(state,[w.Job{..w.job(30,v.Value.Undefined,v.Value.Undefined,mode,0),arguments:arguments}]),receiver);
    }
    if code==4294967284 {return schedule(state,[w.job(26,receiver,v.Value.Text([106,111,105,110]),0,0),w.job(41,receiver,v.Value.Undefined,0,0)]);}
    return fault(state,c.Failure.Capability);
}
fn update_number(program:Program,state:State,job:w.Job,value:v.Value)->State {
    let converted=operations.numeric(value);
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>update_numeric(program,state,job,converted.value));
}
fn update_numeric(program:Program,state:State,job:w.Job,old:v.Value)->State {
    let one=if v.kind(old)==4 {v.Value.BigInteger(Int(1))} else {v.Value.Number(1f64)};
    let value=operations.arithmetic(if job.a==1 {1} else {2},old,one);
    let next=schedule(push(state,value.value),[w.job(22,old,v.Value.Undefined,job.b,0)]);
    return value.failure.fold(fn(error)=>failure(state,error),fn(unit)=>put_reference(program,next,job.reference,value.value));
}
fn key_job(program:Program,state:State,job:w.Job,key:h.Key)->State {
    if job.operation==1 {return read_resolved(program,state,job.left,key);}
    if job.operation==2 {return write_resolved(program,state,job.left,key,job.right);}
    if job.operation==3 {return delete_resolved(state,job.left,key);}
    if job.operation==16 {return namespaces.own(state.objects,state.environments,job.left,key).fold(fn(found)=>push(state,v.Value.Boolean(found.fold(fn(item)=>job.a==0 || item.enumerable,fn(unit)=>false))),fn(error)=>failure(state,error));}
    if job.operation==17 {return h.descriptor(state.objects,job.left,key).fold(fn(found)=>push(state,v.Value.Boolean(found.fold(fn(item)=>true,fn(unit)=>false))),fn(error)=>failure(state,error));}
    return fault(state,c.Failure.InvalidState);
}
fn work_low(program:Program,state:State,job:w.Job,value:v.Value)->State {
    if job.operation==0 {return key_primitive(state,value);}
    if job.operation==1 || job.operation==2 || job.operation==3 {return h.primitive_key(value).fold(fn(key)=>key_job(program,state,job,key),fn(error)=>failure(state,error));}
    if job.operation==4 {return exotic_method(program,state,job,value);}
    if job.operation==5 {return if v.kind(value)==7 {failure(state,c.Failure.Type)} else {push(state,value)};}
    if job.operation==6 {return ordinary_method(program,state,job,value);}
    if job.operation==7 {return if v.kind(value)==7 {ordinary_primitive(program,state,job.left,job.a,job.b+1)} else {push(state,value)};}
    if job.operation==8 {return primitive(program,schedule(state,[w.job(9,value,v.Value.Undefined,job.a,0)]),job.left,if job.a==1 {0} else {1});}
    return fault(state,c.Failure.InvalidState);
}
fn work_high(program:Program,state:State,job:w.Job,value:v.Value)->State {
    if job.operation==10 {return evaluation(state,operations.unary(job.a,value));}
    if job.operation==11 {return push(push(state,value),job.left);}
    if job.operation==12 {return state;}
    if job.operation==15 {return branded(state,job.left,value);}
    if job.operation==16 || job.operation==17 {return h.primitive_key(value).fold(fn(key)=>key_job(program,state,job,key),fn(error)=>failure(state,error));}
    if job.operation==20 {return primitive(program,schedule(state,[w.Job{..job,operation:21}]),value,1);}
    if job.operation==21 {return update_number(program,state,job,value);}
    if job.operation==22 {return push(state,if job.a==1 {job.left} else {value});}
    if job.operation==24 {return State{..state,status:Status.Done,result:value,stack:[]};}
    return fault(state,c.Failure.InvalidState);
}
fn work_array_value(program:Program,state:State,job:w.Job,value:v.Value)->State {
    // Keep the coercion route shallow enough for the reference evaluator's
    // bounded expression nesting, including the ordinary decimal library.
    if job.operation==40 {return to_text_value(schedule(state,[w.Job{..job,operation:43}]),value);}
    if job.operation==37 {return to_text_value(schedule(state,[w.Job{..job,operation:44}]),value);}
    if job.operation==43 {return array_join_piece(state,job,c.value(value));}
    if job.operation==44 {return array_separator(state,job,c.value(value));}
    if job.operation==46 {return to_text_value(schedule(state,[w.job(47,value,v.Value.Undefined,0,0)]),job.left);}
    if job.operation==47 {return push(state,v.Value.Text(operations.text_value(job.left).concat(operations.text_value(value))));}
    if job.operation==28 {return array_length_first(program,state,job,operations.to_number(value));}
    if job.operation==29 {return array_length_second(state,job,operations.to_number(value));}
    if job.operation==30 {return schedule(state,[w.job(26,value,v.Value.Text([108,101,110,103,116,104]),0,0),w.Job{..job,operation:31,left:value}]);}
    if job.operation==31 {return primitive(program,schedule(state,[w.Job{..job,operation:32}]),value,1);}
    if job.operation==32 {return array_method_length(program,state,job,array.to_length(value));}
    if job.operation==39 {return if v.kind(value)<=1 {array_join_piece(state,job,c.value(v.Value.Text([])))} else {
        primitive(program,schedule(state,[w.Job{..job,operation:40}]),value,2)
    };}
    if job.operation==41 {return if callable(state,value) {call_value(program,state,value,job.left,[])} else {native_to_string(program,state,job.left)};}
    return fault(state,c.Failure.InvalidState);
}
fn work(program:Program,state:State)->State {
    let job=state.jobs.at_or(0,w.job(4294967295,v.Value.Undefined,v.Value.Undefined,0,0));
    let next=State{..state,jobs:state.jobs.drop(1)};
    // Disjoint extended jobs have their own dispatcher. Basic property/call
    // operations must not retain every later family guard during execution.
    if job.operation>=67 {return work_extended(program,next,job);}
    // Converted binary operands are ready here. Dispatch directly so numeric
    // remainder does not spend the reference nesting budget in work routing.
    if job.operation==9 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {
        binary_primitives(pop(next,1),job,top(next))
    };}
    // Constructor preparation and prototype installation already carry their
    // complete operands. Keep them out of the class-work routing chain so
    // subclass construction leaves nesting budget for ordinary heap access.
    // This consumes the same job and stack value, with no extra VM step.
    if job.operation==50 {return construct_dispatch(program,next,job);}
    if job.operation==51 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {
        construct_prototype(program,pop(next,1),job,top(next))
    };}
    // Both call routes already carry complete operands. Share the existing
    // early call guard so ordinary JS calls leave nesting budget for frames
    // without growing the work function's checked executable AST spine.
    if job.operation==25 || job.operation==27 {return work_call(program,next,job);}
    // Class-element registration only mutates ordinary class metadata. Keep
    // it outside the general work chain so the checked reference evaluator
    // can reach that mutation without spending its nesting budget dispatching.
    if job.operation==66 {return register_class_element(next,job.a!=0,job.b!=0);}
    // A converted update already has its numeric input on the stack. Route it
    // directly, avoiding dispatcher nesting around the ordinary cell write.
    // This is the same operation/pop as work_value -> work_high, with no new
    // work item, observable call or wire-state change.
    if job.operation==21 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {
        update_number(program,pop(next,1),job,top(next))
    };}
    if job.operation==2 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {
        property_write_ready(program,pop(next,1),job,top(next))
    };}
    return work_tail(program,next,job);
}
fn work_extended(program:Program,next:State,job:w.Job)->State {
    if job.operation>=151 && job.operation<=165 {return if job.operation==165 {weak_upsert_work(next,job)} else {set_operation_work(program,next,job)};}
    if job.operation>=147 && job.operation<=150 {return instance_work(program,next,job);}
    if job.operation>=139 && job.operation<=146 {return map_extra_work(program,next,job);}
    if job.operation>=123 && job.operation<=138 {return collection_work(program,next,job);}
    if job.operation==121 || job.operation==122 {return if job.operation==121 {enumeration_step(next,job.left)} else {arguments_work(next,job)};}
    if job.operation>=100 && job.operation<=111 {return iterator_work(program,next,job);}
    if job.operation>=112 && job.operation<=120 {return pattern_work(program,next,job);}
    if job.operation==99 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {symbol_converted(pop(next,1),job.a,top(next))};}
    if job.operation>=95 && job.operation<=98 {return bound_work(program,next,job);}
    if job.operation>=91 && job.operation<=94 {return call_list_work(program,next,job);}
    if job.operation==89 {return h.primitive_key(job.right).fold(fn(key)=>reflection_own(next,job,key),fn(error)=>failure(next,error));}
    if job.operation==90 {return allocated(next,object_ops.descriptor(next.objects,
        descriptors.merge(h.data(h.Key.Text([]),v.Value.Undefined,false,false,false),job.descriptor)));}
    if job.operation>=85 && job.operation<=88 {return prototype_work(program,next,job);}
    if job.operation>=80 && job.operation<=84 {return aggregate_work(program,next,job);}
    if job.operation==76 {return h.primitive_key(job.right).fold(fn(key)=>super_receiver_ready(program,next,job.left,key,job.third),fn(error)=>failure(next,error));}
    if job.operation==77 {return h.primitive_key(job.right).fold(fn(key)=>super_write_receiver(program,next,job.left,key,job.third,
        h.data(key,job.third,descriptors.bool_or(job.descriptor.writable,true),descriptors.bool_or(job.descriptor.enumerable,true),descriptors.bool_or(job.descriptor.configurable,true))),fn(error)=>failure(next,error));}
    if job.operation==78 {return h.primitive_key(job.right).fold(fn(key)=>reflection_receiver_ready(program,next,job.left,key,job.third),fn(error)=>failure(next,error));}
    if job.operation==79 {return h.primitive_key(job.right).fold(fn(key)=>mutation(next,namespaces.field(next.objects,next.environments,job.left,key,job.third)),fn(error)=>failure(next,error));}
    if job.operation>=67 && job.operation<=75 {return reflection_work(program,next,job);}
    return work_tail(program,next,job);
}
fn property_write_ready(program:Program,state:State,job:w.Job,value:v.Value)->State {
    return h.primitive_key(value).fold(fn(key)=>write_resolved(program,state,job.left,key,job.right),fn(error)=>failure(state,error));
}
fn work_tail(program:Program,next:State,job:w.Job)->State {
    if job.operation==65 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {to_text_value(pop(next,1),top(next))};}
    if job.operation==48 {return to_text_primitive(next,job.left);}
    if job.operation==36 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {array_pop_value(program,pop(next,1),job,top(next))};}
    if job.operation==64 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {
        abstract_equality(program,pop(next,1),job.a,if job.b==0 {top(next)} else {job.left},if job.b==0 {job.left} else {top(next)})
    };}
    return if job.operation>=50 {work_class(program,next,job)} else {work_remaining(program,next,job)};
}
fn work_class(program:Program,next:State,job:w.Job)->State {
    if job.operation==54 {return read_ready(program,next,job.left,job.right);}
    if job.operation==55 {return class_initialize_next(program,next,job);}
    if job.operation==56 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {class_initialize_value(pop(next,1),job,top(next))};}
    if job.operation==57 {return constructor_enter(program,next,job);}
    if job.operation==58 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {super_bind(program,pop(next,1),job,top(next))};}
    if job.operation==59 {return push(next,job.left);}
    if job.operation==60 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {heritage_prototype(next,top(next))};}
    if job.operation==61 || job.operation==62 {return if length(next.stack)==0 {fault(next,c.Failure.InvalidState)} else {
        h.primitive_key(top(next)).fold(fn(key)=>super_key(program,pop(next,1),job,key),fn(error)=>failure(next,error))
    };}
    if job.operation==63 {return h.primitive_key(job.right).fold(fn(key)=>h.descriptor(next.objects,job.left,key).fold(fn(found)=>read_descriptor(program,next,job.third,found),fn(error)=>failure(next,error)),fn(error)=>failure(next,error));}
    if job.operation==52 {return array_method_ready(program,next,job);}
    if job.operation==53 {return failure(next,if job.a==1 {c.Failure.Reference} else {if job.a==2 {c.Failure.Type} else {if job.a==3 {c.Failure.Range} else {c.Failure.Syntax}}});}
    return fault(next,c.Failure.InvalidState);
}
fn work_call(program:Program,next:State,job:w.Job)->State {
    if job.operation==25 {return call_dispatch(program,next,job.left,job.right,job.arguments);}
    return native_call(program,next,job.a,job.left,job.arguments);
}
fn work_remaining(program:Program,next:State,job:w.Job)->State {
    if job.operation==49 {return write_resolved(program,schedule(next,[w.job(35,v.Value.Undefined,job.third,0,0)]),job.left,array.length_key(),job.right);}
    if job.operation==25 {return call_dispatch(program,next,job.left,job.right,job.arguments);}
    if job.operation==27 {return native_call(program,next,job.a,job.left,job.arguments);}
    if job.operation==26 {return h.primitive_key(job.right).fold(fn(key)=>read_resolved(program,next,job.left,key),fn(error)=>failure(next,error));}
    return if job.operation>=28 {work_array(program,next,job)} else {work_value(program,next,job)};
}
fn work_array(program:Program,state:State,job:w.Job)->State {
    if job.operation==42 {return integer_text_step(state,job);}
    if job.operation==33 {return array_push_next(program,state,job);}
    if job.operation==34 || job.operation==35 {return push(state,job.right);}
    if job.operation==38 {return array_join_next(program,state,job);}
    return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {work_array_value(program,pop(state,1),job,top(state))};
}

// ToString first applies string-hint ToPrimitive. Unlike ToPropertyKey, a
// Symbol result must throw. Formatting remains resumable ordinary Ink work.
fn string_conversion(program:Program,state:State,value:v.Value)->State {
    return if v.kind(value)!=7 {to_text_value(state,value)} else {
        primitive(program,schedule(state,[w.job(65,v.Value.Undefined,v.Value.Undefined,0,0)]),value,2)
    };
}
fn to_text_value(state:State,value:v.Value)->State {
    return schedule(state,[w.job(48,value,v.Value.Undefined,0,0)]);
}
fn to_text_primitive(state:State,value:v.Value)->State {
    return match value {
        v.Value.BigInteger(n)=>schedule(state,[w.Job{..w.job(42,v.Value.Undefined,v.Value.Undefined,0,0),formatting:Some(integer_text.start(n))}]),
        v.Value.Undefined=>evaluation(state,operations.to_text(value)),v.Value.Null=>evaluation(state,operations.to_text(value)),
        v.Value.Boolean(b)=>evaluation(state,operations.to_text(value)),v.Value.Number(n)=>evaluation(state,operations.to_text(value)),
        v.Value.Text(s)=>push(state,value),v.Value.Symbol(id)=>failure(state,c.Failure.Type),v.Value.Object(id)=>fault(state,c.Failure.InvalidState),
    };
}
fn integer_text_step(state:State,job:w.Job)->State {
    return job.formatting.fold(fn(format)=>integer_text_next(state,job,integer_text.step(format)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn integer_text_next(state:State,job:w.Job,format:integer_text.State)->State {
    return if format.done {push(state,v.Value.Text(format.text))} else {schedule(state,[w.Job{..job,formatting:Some(format)}])};
}
fn work_value(program:Program,state:State,job:w.Job)->State {
    return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {
        if job.operation<10 {work_low(program,pop(state,1),job,top(state))} else {work_high(program,pop(state,1),job,top(state))}
    };
}
fn delete_reference(program:Program,state:State)->State {
    let n=length(state.references);
    let reference=state.references.at_or(n-1,w.Reference.Unresolvable(0));
    let next=State{..state,references:state.references.take(n-1)};
    return if n==0 {fault(state,c.Failure.InvalidState)} else {match reference {
        w.Reference.Property(property)=>if v.kind(property.base)<=1 {failure(next,c.Failure.Type)} else {key(program,schedule(next,[w.job(3,property.base,v.Value.Undefined,0,0)]),property.key)},
        w.Reference.Super(property)=>failure(next,c.Failure.Reference),
        w.Reference.Binding(binding)=>fault(state,c.Failure.InvalidState),w.Reference.Unresolvable(key)=>fault(state,c.Failure.InvalidState),
    }};
}
fn instruction_property(program:Program,state:State,code:Instruction)->State {
    if code.operation>=42 {return instruction_class(program,state,code);}
    if code.operation==30 {return prepare_property(state);}
    if code.operation==31 {return method(program,state);}
    if code.operation==32 {return call_method(program,state,code.a);}
    if code.operation==33 {return allocated(state,h.literal(state.objects));}
    if code.operation==34 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {key(program,pop(state,1),top(state))};}
    if code.operation==35 {return define_literal(state,code.a,code.b);}
    if code.operation==36 {return delete_reference(program,state);}
    if code.operation==37 {return receivers.get(state.this_cells,state.this_id).fold(fn(value)=>push(state,value),fn(error)=>failure(state,error));}
    if code.operation==38 {return allocated(state,h.array(state.objects,0));}
    if code.operation==39 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {
        write_data_primitive(state,top(state),h.Key.Text([108,101,110,103,116,104]),v.Value.Number(f64_from_u32(code.a)))
    };}
    if code.operation==40 {return construct(program,state,code.a);}
    if code.operation==41 {return push(state,state.new_target);}
    return fault(state,c.Failure.Capability);
}
fn instruction_class(program:Program,state:State,code:Instruction)->State {
    // Keep independent opcode families shallow. Adding a later instruction
    // must not consume the reference evaluator's nesting budget on every
    // earlier class/parameter operation. Dispatch adds no VM work or steps.
    if code.operation>=60 {return instruction_sequence(program,state,code);}
    if code.operation>=54 {return instruction_parameter(program,state,code);}
    if code.operation>=48 {return instruction_heritage(program,state,code);}
    return instruction_class_definition(program,state,code);
}
fn instruction_sequence(program:Program,state:State,code:Instruction)->State {
    if code.operation==64 {return if length(state.stack)<2 {fault(state,c.Failure.InvalidState)} else {
        instance_operator(program,pop(state,2),state.stack.at_or(length(state.stack)-2,v.Value.Undefined),top(state))
    };}
    if code.operation==63 {return enumeration_instruction(state,code.a);}
    if code.operation==60 {return array_builder(state,code.a!=0);}
    if code.operation==61 {return if code.a==0 {spread_start(program,state)} else {pattern_instruction(program,state,code.a)};}
    if code.operation==62 {return dynamic_call(program,state,code.a);}
    return fault(state,c.Failure.Capability);
}
fn instruction_parameter(program:Program,state:State,code:Instruction)->State {
    if code.operation==56 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {if v.kind(top(state))<=1 {failure(state,c.Failure.Type)} else {state}};}
    if code.operation==57 {return if code.a>=length(state.stack) {fault(state,c.Failure.InvalidState)} else {push(state,state.stack.at_or(length(state.stack)-1-code.a,v.Value.Undefined))};}
    if code.operation==58 {return copy_data(state);}
    if code.operation==59 {return initialize_prepared(state);}
    if code.operation==54 {return parameter_instruction(program,state,code);}
    if code.operation==55 {return enter(state,true);}
    return fault(state,c.Failure.Capability);
}
fn instruction_class_definition(program:Program,state:State,code:Instruction)->State {
    if code.operation==42 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {mutation(state,classes.mark(state.objects,top(state)))};}
    if code.operation==43 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {
        classes.prototype(state.objects,top(state)).fold(fn(value)=>push(pop(state,1),value),fn(error)=>failure(state,error))
    };}
    if code.operation==44 {return define_class_method(state,code.a);}
    if code.operation==45 {return if length(state.stack)<2 {fault(state,c.Failure.InvalidState)} else {
        h.primitive_key(state.stack.at_or(length(state.stack)-2,v.Value.Undefined)).fold(fn(key)=>infer_name(state,top(state),key,0),fn(error)=>failure(state,error))
    };}
    if code.operation==46 {return schedule(state,[w.job(66,v.Value.Undefined,v.Value.Undefined,code.a,code.b)]);}
    if code.operation==47 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {
        schedule(state,[w.job(55,top(state),top(state),1,0)])
    };}
    return fault(state,c.Failure.Capability);
}
fn instruction_heritage(program:Program,state:State,code:Instruction)->State {
    if code.operation==48 {return prepare_super(state);}
    if code.operation==49 {return super_call(program,state,code.a,false);}
    if code.operation==50 {return super_call(program,state,0,true);}
    if code.operation==51 {return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {prepare_heritage(program,state,top(state))};}
    if code.operation==52 {return inherit_class(state);}
    if code.operation==53 {return prepare_super_reference(state);}
    return fault(state,c.Failure.Capability);
}
fn parameter_instruction(program:Program,state:State,code:Instruction)->State {
    if code.b==3 {return save_continuation(state,code.a);}
    if code.b==4 {return e.read(state.environments,state.environment,code.a).fold(fn(value)=>
        control.resume(value,length(program.code)).fold(fn(pc)=>State{..state,pc:pc},fn(error)=>fault(state,error)),fn(error)=>fault(state,error));}
    return if code.b==2 {arguments_binding(state,code.a)} else {parameter_argument(state,code.a,code.b!=0)};
}
fn save_continuation(state:State,key:u32)->State {
    let declared=updated(state,e.declare_var(state.environments,state.environment,key));
    return if declared.status!=Status.Running {declared} else {
        updated(declared,e.assign(declared.environments,declared.environment,key,control.continuation(state.pc+1)))
    };
}
fn parameter_argument(state:State,index:u32,rest:Bool)->State {
    if length(state.frames)==0 {return fault(state,c.Failure.InvalidState);}
    let arguments=state.frames.at_or(length(state.frames)-1,missing_frame()).arguments;
    return if rest {allocated(state,object_ops.value_array(state.objects,arguments.drop(index)))} else {push(state,arguments.at_or(index,v.Value.Undefined))};
}
fn arguments_binding(state:State,key:u32)->State {
    if length(state.frames)==0 {return fault(state,c.Failure.InvalidState);}
    let arguments=state.frames.at_or(length(state.frames)-1,missing_frame()).arguments;
    let allocated=arguments_objects.create(state.objects,length(arguments));
    return schedule(State{..state,objects:allocated.objects},[w.Job{..w.job(122,v.Value.Object(allocated.id),v.Value.Undefined,key,0),arguments:arguments}]);
}
fn arguments_work(state:State,job:w.Job)->State {
    return h.identity(job.left).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>
        if job.b<length(job.arguments) {
            schedule(State{..state,objects:h.replace(state.objects,id,h.Object{..object,properties:object.properties.concat([arguments_objects.index(job.b,job.arguments.at_or(job.b,v.Value.Undefined))])})},[w.Job{..job,b:job.b+1}])
        } else {arguments_finished(state,job,id,object)},fn(error)=>fault(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn arguments_finished(state:State,job:w.Job,id:u64,object:h.Object)->State {
    let objects=h.replace(state.objects,id,h.Object{..object,properties:object.properties.concat(arguments_objects.finish(state.arguments_intrinsics))});
    return updated(State{..state,objects:objects},e.declare(state.environments,state.environment,job.a,false,true,job.left));
}

fn define_class_method(state:State,kind:u32)->State {
    let n=length(state.stack);
    let owner=state.stack.at_or(n-3,v.Value.Undefined);
    let raw=state.stack.at_or(n-2,v.Value.Undefined);
    let method=top(state);
    return if n<3 {fault(state,c.Failure.InvalidState)} else {
        h.primitive_key(raw).fold(fn(key)=>class_method_named(infer_name(pop(state,3),method,key,kind),owner,key,method,kind),fn(error)=>failure(state,error))
    };
}
fn class_method_named(state:State,owner:v.Value,key:h.Key,method:v.Value,kind:u32)->State {
    return if state.status!=Status.Running {state} else {mutation(state,classes.define(state.objects,owner,key,method,kind))};
}
fn register_class_element(state:State,static:Bool,block:Bool)->State {
    let n=length(state.stack);
    let count:u32=if block {2} else {3};
    let owner=state.stack.at_or(n-count,v.Value.Undefined);
    let initializer=top(state);
    return if n<count {fault(state,c.Failure.InvalidState)} else {
        if block {mutation(pop(state,count),classes.register(state.objects,owner,h.ClassElement{key:None,initializer:initializer},static))} else {
            h.primitive_key(state.stack.at_or(n-2,v.Value.Undefined)).fold(fn(key)=>mutation(pop(state,count),
                classes.register(state.objects,owner,h.ClassElement{key:Some(key),initializer:initializer},static)),fn(error)=>failure(state,error))
        }
    };
}
fn class_initialize_next(program:Program,state:State,job:w.Job)->State {
    let elements=classes.elements(state.objects,job.left,job.a!=0);
    let element=elements.at_or(job.b,h.ClassElement{key:None,initializer:v.Value.Undefined});
    return if job.b>=length(elements) {state} else {
        call_value(program,schedule(state,[w.Job{..job,operation:56}]),element.initializer,job.right,[])
    };
}
fn class_initialize_value(state:State,job:w.Job,value:v.Value)->State {
    let element=classes.elements(state.objects,job.left,job.a!=0).at_or(job.b,h.ClassElement{key:None,initializer:v.Value.Undefined});
    let next=w.Job{..job,operation:55,b:job.b+1};
    return element.key.fold(fn(key)=>schedule(state,[w.Job{..w.job(79,job.right,object_ops.key_value(key),0,0),third:value},next]),fn(unit)=>schedule(state,[next]));
}

fn array_length_first(program:Program,state:State,job:w.Job,converted:c.Evaluation)->State {
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>match converted.value {
        v.Value.Number(n)=>primitive(program,schedule(state,[w.job(29,job.left,v.Value.Undefined,number.uint32(n),0)]),job.right,1),
        v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>fault(state,c.Failure.InvalidState),v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),
        v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),v.Value.Object(id)=>fault(state,c.Failure.InvalidState),
    });
}
fn array_length_second(state:State,job:w.Job,converted:c.Evaluation)->State {
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>match converted.value {
        v.Value.Number(n)=>if n==f64_from_u32(job.a) {set_array_size(state,job.left,job.a)} else {failure(state,c.Failure.Range)},
        v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>fault(state,c.Failure.InvalidState),v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),
        v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),v.Value.Object(id)=>fault(state,c.Failure.InvalidState),
    });
}
fn set_array_size(state:State,base:v.Value,size:u32)->State {
    return match base {
        v.Value.Object(id)=>h.object(state.objects,id).fold(fn(object)=>if object.array_exotic {
            mutation(state,h.array_length(state.objects,id,object,size,h.array_writable(object)))
        } else {fault(state,c.Failure.InvalidState)},fn(error)=>failure(state,error)),
        v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>fault(state,c.Failure.InvalidState),v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),
        v.Value.Number(n)=>fault(state,c.Failure.InvalidState),v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),
    };
}

// Ordinary and class construction, including derived this environments.
// Proxy and additional intrinsic construction remain open; no app library name is recognized.
fn constructable(program:Program,state:State,value:v.Value)->Bool {
    return match value {
        v.Value.Object(id)=>h.object(state.objects,id).fold(fn(object)=>object.bound.fold(fn(bound)=>bound.constructable,fn(unit)=>object.call.fold(fn(closure)=>
            closure.function==4294967283 || closure.function==4294967238 || closure.function==4294967223 || closure.function==4294967222 || closure.function==4294967188 || closure.function==4294967187 || (closure.function<length(program.functions) && program.functions.at_or(closure.function,missing_function()).constructable),fn(unit)=>false)),fn(error)=>false),
        v.Value.Undefined=>false,v.Value.Null=>false,v.Value.Boolean(b)=>false,v.Value.Number(n)=>false,v.Value.Text(s)=>false,v.Value.BigInteger(n)=>false,v.Value.Symbol(id)=>false,
    };
}
fn construct(program:Program,state:State,count:u32)->State {
    let n=length(state.stack);
    let base=if count<n {n-count-1} else {0};
    let callee=state.stack.at_or(base,v.Value.Undefined);
    return if count>=n {fault(state,c.Failure.InvalidState)} else {
        schedule(State{..state,stack:state.stack.take(base)},[w.Job{..w.job(50,callee,callee,0,0),arguments:state.stack.drop(base+1)}])
    };
}
fn construct_dispatch(program:Program,state:State,job:w.Job)->State {
    return if !constructable(program,state,job.left) {failure(state,c.Failure.Type)} else {
        h.identity(job.left).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>construct_object(program,state,job,object),fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState))
    };
}
fn construct_object(program:Program,state:State,job:w.Job,object:h.Object)->State {
    if object.bound!=None {return object.bound.fold(fn(bound)=>bound_construct(state,job,bound),fn(unit)=>fault(state,c.Failure.InvalidState));}
    return object.call.fold(fn(closure)=>if closure.function==4294967238 {failure(state,c.Failure.Type)} else {
            if closure.function==4294967283 && job.left==job.right {object_constructor(state,job.arguments.at_or(0,v.Value.Undefined))} else {
            if closure.derived_constructor {constructor_enter(program,state,w.Job{..job,operation:57})} else {
                read_resolved(program,schedule(state,[w.Job{..job,operation:51}]),job.right,h.Key.Text([112,114,111,116,111,116,121,112,101]))
            }}},fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn constructor_prototype(value:v.Value)->u64 {
    return match value {v.Value.Object(id)=>id,v.Value.Undefined=>0,v.Value.Null=>0,v.Value.Boolean(b)=>0,v.Value.Number(n)=>0,v.Value.Text(s)=>0,v.Value.BigInteger(n)=>0,v.Value.Symbol(id)=>0};
}
fn construct_prototype(program:Program,state:State,job:w.Job,prototype:v.Value)->State {
    let native=h.identity(job.left).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>object.call.fold(fn(closure)=>closure.function,fn(unit)=>0),fn(error)=>0),fn(unit)=>0);
    if native==4294967223 || native==4294967222 {return collection_construct(program,state,job,prototype,native==4294967222);}
    if native==4294967188 || native==4294967187 {return weak_construct(program,state,job,prototype,native==4294967187);}
    let allocated=h.allocate(state.objects,h.Object{..h.empty(),prototype:Some(constructor_prototype(prototype))});
    let next=State{..state,objects:allocated.objects};
    let instance=v.Value.Object(allocated.id);
    return schedule(next,[w.job(55,job.left,instance,0,0),w.Job{..job,operation:57,third:instance}]);
}
fn constructor_enter(program:Program,state:State,job:w.Job)->State {
    return match job.left {
        v.Value.Object(id)=>h.object(state.objects,id).fold(fn(object)=>object.call.fold(fn(closure)=>
            if closure.function==4294967283 {push(state,job.third)} else {
                call_closure_context(program,state,closure,job.third,job.arguments,job.right,if closure.derived_constructor {None} else {Some(job.third)},closure.derived_constructor)
            },fn(unit)=>fault(state,c.Failure.InvalidState)),fn(error)=>failure(state,error)),
        v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>fault(state,c.Failure.InvalidState),v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),v.Value.Number(n)=>fault(state,c.Failure.InvalidState),
        v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),
    };
}

// Array methods are work items, so getters, coercions, setters and user calls
// execute in source order and remain resumable. Lengths are Numbers up to the
// safe-integer bound; only the argument-list cursor is a machine word.
fn array_method_length(program:Program,state:State,job:w.Job,converted:c.Evaluation)->State {
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>schedule(state,[w.Job{..job,operation:52,right:converted.value}]));
}
fn array_method_ready(program:Program,state:State,job:w.Job)->State {
    let size=array.number(job.right);
    if job.a==0 {return if size+f64_from_u32(length(job.arguments))>9007199254740991f64 {failure(state,c.Failure.Type)} else {schedule(state,[w.Job{..job,operation:33,b:0}])};}
    if job.a==1 {
        return if size==0f64 {write_resolved(program,schedule(state,[w.job(35,v.Value.Undefined,v.Value.Undefined,0,0)]),job.left,array.length_key(),v.Value.Number(0f64))} else {
            read_resolved(program,schedule(state,[w.Job{..job,operation:36,right:v.Value.Number(size-1f64)}]),job.left,array.key(size-1f64))
        };
    }
    let separator=job.arguments.at_or(0,v.Value.Undefined);
    return if v.kind(separator)==0 {array_separator(state,job,c.value(v.Value.Text([44])))} else {
        primitive(program,schedule(state,[w.Job{..job,operation:37}]),separator,2)
    };
}
fn array_push_next(program:Program,state:State,job:w.Job)->State {
    let index=array.number(job.right)+f64_from_u32(job.b);
    return if job.b>=length(job.arguments) {
        write_resolved(program,schedule(state,[w.job(34,v.Value.Undefined,v.Value.Number(index),0,0)]),job.left,array.length_key(),v.Value.Number(index))
    } else {
        write_resolved(program,schedule(state,[w.Job{..job,b:job.b+1}]),job.left,array.key(index),job.arguments.at_or(job.b,v.Value.Undefined))
    };
}
fn array_pop_value(program:Program,state:State,job:w.Job,value:v.Value)->State {
    return match job.left {
        v.Value.Object(id)=>array_pop_delete(program,state,job,value,h.erase(state.objects,id,array.key(array.number(job.right)))),
        v.Value.Undefined=>fault(state,c.Failure.InvalidState),v.Value.Null=>fault(state,c.Failure.InvalidState),v.Value.Boolean(b)=>fault(state,c.Failure.InvalidState),
        v.Value.Number(n)=>fault(state,c.Failure.InvalidState),v.Value.Text(s)=>fault(state,c.Failure.InvalidState),v.Value.BigInteger(n)=>fault(state,c.Failure.InvalidState),v.Value.Symbol(id)=>fault(state,c.Failure.InvalidState),
    };
}
fn array_pop_delete(program:Program,state:State,job:w.Job,value:v.Value,deleted:h.Mutation)->State {
    let next=State{..state,objects:deleted.objects};
    return deleted.failure.fold(fn(error)=>if error==c.Failure.Capability || error==c.Failure.InvalidState {fault(next,error)} else {
        schedule(next,[w.job(53,v.Value.Undefined,v.Value.Undefined,failure_code(error),0)])
    },fn(unit)=>
        schedule(next,[w.Job{..job,operation:49,third:value}]));
}
fn array_separator(state:State,job:w.Job,converted:c.Evaluation)->State {
    let active=array_join_pending(state.jobs,job.left) || foldl(state.frames,false,fn(frame)=>fn(found)=>found || array_join_pending(frame.jobs,job.left));
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>if active {push(state,v.Value.Text([]))} else {schedule(state,[w.Job{..job,operation:38,third:converted.value,arguments:[v.Value.Number(0f64),v.Value.Text([])]}])});
}
fn array_join_pending(jobs:List<w.Job>,receiver:v.Value)->Bool {
    return foldl(jobs,false,fn(job)=>fn(found)=>found || ((job.operation==39 || job.operation==40) && v.strict_equal(job.left,receiver)));
}
fn array_join_next(program:Program,state:State,job:w.Job)->State {
    let index=array.number(job.arguments.at_or(0,v.Value.Undefined));
    return if index>=array.number(job.right) {push(state,job.arguments.at_or(1,v.Value.Text([])))} else {
        read_resolved(program,schedule(state,[w.Job{..job,operation:39}]),job.left,array.key(index))
    };
}
fn array_join_piece(state:State,job:w.Job,converted:c.Evaluation)->State {
    let index=array.number(job.arguments.at_or(0,v.Value.Undefined));
    let accumulated=operations.text_value(job.arguments.at_or(1,v.Value.Text([])));
    let separator:List<u32>=if index==0f64 {[]} else {operations.text_value(job.third)};
    let result=v.Value.Text(accumulated.concat(separator).concat(operations.text_value(converted.value)));
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>schedule(state,[w.Job{..job,operation:38,arguments:[v.Value.Number(index+1f64),result]}]));
}

// The function environment owns this binding. Arrows share its cell identity.
fn current_cell(state:State)->receivers.Cell {return state.this_cells.at_or(state.this_id,receivers.empty());}
fn prepare_super(state:State)->State {
    return h.parent(state.objects,current_cell(state).function).fold(fn(value)=>push(state,value),fn(error)=>failure(state,error));
}
fn super_call(program:Program,state:State,count:u32,forward:Bool)->State {
    let n=length(state.stack);
    let base=if count<n {n-count-1} else {0};
    let cell=current_cell(state);
    let arguments=if forward {cell.arguments} else {state.stack.drop(base+1)};
    return if count>=n {fault(state,c.Failure.InvalidState)} else {
        schedule(State{..state,stack:state.stack.take(base)},[
            w.Job{..w.job(50,state.stack.at_or(base,v.Value.Undefined),state.new_target,0,0),arguments:arguments},
            w.job(58,cell.function,v.Value.Undefined,state.this_id,0)])
    };
}
fn super_bind(program:Program,state:State,job:w.Job,instance:v.Value)->State {
    let bound=receivers.bind(state.this_cells,job.a,instance);
    let next=State{..state,this_cells:bound.cells};
    return bound.failure.fold(fn(error)=>failure(next,error),fn(unit)=>schedule(next,[w.job(55,job.left,instance,0,0),w.job(59,instance,v.Value.Undefined,0,0)]));
}
fn prepare_heritage(program:Program,state:State,parent:v.Value)->State {
    return if parent==v.Value.Null {push(state,v.Value.Null)} else {
        if !constructable(program,state,parent) {failure(state,c.Failure.Type)} else {
            read_resolved(program,schedule(state,[w.job(60,v.Value.Undefined,v.Value.Undefined,0,0)]),parent,h.Key.Text([112,114,111,116,111,116,121,112,101]))
        }
    };
}
fn heritage_prototype(state:State,prototype:v.Value)->State {
    return if v.kind(prototype)==7 || v.kind(prototype)==1 {state} else {failure(state,c.Failure.Type)};
}
fn inherit_class(state:State)->State {
    let n=length(state.stack);
    let value=top(state);
    return if n<3 {fault(state,c.Failure.InvalidState)} else {
        push(mutation(pop(state,3),classes.inherit(state.objects,value,state.stack.at_or(n-3,v.Value.Undefined),state.stack.at_or(n-2,v.Value.Undefined))),value)
    };
}
fn prepare_super_reference(state:State)->State {
    let n=length(state.stack);
    let cell=current_cell(state);
    return if n<2 {fault(state,c.Failure.InvalidState)} else {
        cell.home.fold(fn(home)=>h.parent(state.objects,v.Value.Object(home)).fold(fn(base)=>
            State{..pop(state,2),references:state.references.concat([w.Reference.Super(w.SuperReference{base:base,receiver:state.stack.at_or(n-2,v.Value.Undefined),key:top(state)})])},
            fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState))
    };
}
fn super_property(program:Program,state:State,property:w.SuperReference,value:v.Value,write:Bool)->State {
    return if v.kind(property.base)<=1 {failure(state,c.Failure.Type)} else {
        key(program,schedule(state,[w.Job{..w.job(if write {62} else {61},property.base,value,0,0),third:property.receiver}]),property.key)
    };
}
fn super_key(program:Program,state:State,job:w.Job,key:h.Key)->State {
    let raw=match key {h.Key.Text(s)=>v.Value.Text(s),h.Key.Symbol(id)=>v.Value.Symbol(id)};
    return if job.operation==61 {
        schedule(state,[w.Job{..w.job(63,job.left,raw,0,0),third:job.third}])
    } else {
        h.set_descriptor(state.objects,job.left,key).fold(fn(found)=>found.fold(fn(item)=>super_set_descriptor(program,state,job.third,key,job.right,item),
            fn(unit)=>super_set_receiver(program,state,job.third,key,job.right)),fn(error)=>failure(state,error))
    };
}
fn super_set_descriptor(program:Program,state:State,receiver:v.Value,key:h.Key,value:v.Value,item:h.Property)->State {
    if item.reserved {return fault(state,c.Failure.Capability);}
    if item.accessor {return if v.kind(item.setter)==0 {failure(state,c.Failure.Type)} else {
        call_value(program,schedule(state,[w.job(12,v.Value.Undefined,v.Value.Undefined,0,0)]),item.setter,receiver,[value])
    };}
    return if item.writable {super_set_receiver(program,state,receiver,key,value)} else {failure(state,c.Failure.Type)};
}
fn super_set_receiver(program:Program,state:State,receiver:v.Value,key:h.Key,value:v.Value)->State {
    return schedule(state,[w.Job{..w.job(76,receiver,object_ops.key_value(key),0,0),third:value}]);
}
fn super_receiver_ready(program:Program,state:State,receiver:v.Value,key:h.Key,value:v.Value)->State {
    return if v.kind(receiver)!=7 {failure(state,c.Failure.Type)} else {
        namespaces.own(state.objects,state.environments,receiver,key).fold(fn(found)=>found.fold(fn(item)=>
            if item.reserved {fault(state,c.Failure.Capability)} else {if item.accessor || !item.writable {failure(state,c.Failure.Type)} else {super_schedule_receiver(state,receiver,key,value,item)}},
            fn(unit)=>super_schedule_receiver(state,receiver,key,value,h.data(key,value,true,true,true))),fn(error)=>failure(state,error))
    };
}
fn super_schedule_receiver(state:State,receiver:v.Value,key:h.Key,value:v.Value,item:h.Property)->State {
    return schedule(state,[w.Job{..w.job(77,receiver,object_ops.key_value(key),0,0),third:value,
        descriptor:descriptors.Descriptor{..descriptors.empty(),writable:Some(item.writable),enumerable:Some(item.enumerable),configurable:Some(item.configurable)}}]);
}
fn super_write_receiver(program:Program,state:State,receiver:v.Value,key:h.Key,value:v.Value,item:h.Property)->State {
    return match receiver {
        v.Value.Object(id)=>h.object(state.objects,id).fold(fn(object)=>if object.module_namespace {
            mutation(state,namespaces.define(state.objects,state.environments,id,h.Property{..item,value:value,live:None}))
        } else {write_data(program,state,receiver,key,value)},fn(error)=>failure(state,error)),
        v.Value.Undefined=>failure(state,c.Failure.Type),v.Value.Null=>failure(state,c.Failure.Type),v.Value.Boolean(b)=>failure(state,c.Failure.Type),
        v.Value.Number(n)=>failure(state,c.Failure.Type),v.Value.BigInteger(n)=>failure(state,c.Failure.Type),v.Value.Text(s)=>failure(state,c.Failure.Type),v.Value.Symbol(id)=>failure(state,c.Failure.Type),
    };
}
fn literal_home(state:State,value:v.Value,owner:v.Value,set:Bool)->State {
    return if state.status!=Status.Running || !set {state} else {mutation(state,h.set_home(state.objects,value,owner))};
}

// Abstract equality must not coerce two objects or an object versus nullish.
// Boolean conversion is pure; observable ToPrimitive uses the default hint.
fn abstract_equality(program:Program,state:State,operation:u32,left:v.Value,right:v.Value)->State {
    let a=equality.boolean_number(left);
    let b=equality.boolean_number(right);
    return if equality.needs_conversion(a,b) {
        if v.kind(a)==7 {primitive(program,schedule(state,[w.job(64,b,v.Value.Undefined,operation,0)]),a,0)} else {
            primitive(program,schedule(state,[w.job(64,a,v.Value.Undefined,operation,1)]),b,0)
        }
    } else {
        equality.compare(a,b).fold(fn(equal)=>push(state,v.Value.Boolean(if operation==22 {equal} else {!equal})),fn(error)=>failure(state,error))
    };
}

fn binary_primitives(state:State,job:w.Job,value:v.Value)->State {
    if job.a==1 && (v.kind(job.left)==5 || v.kind(value)==5) {
        return to_text_value(schedule(state,[w.job(46,value,v.Value.Undefined,0,0)]),job.left);
    }
    return evaluation(state,if job.a>=9 && job.a<=12 {relational.compare(job.a,job.left,value)} else {operations.binary(job.a,job.left,value)});
}

// Collection operations are ordinary resumable work, not host Map/Set calls.
fn collection_update(state:State,receiver:v.Value,data:keyed.Data,result:v.Value)->State {
    return collections.update(state.objects,receiver,data).fold(fn(objects)=>push(State{..state,objects:objects},result),fn(error)=>failure(state,error));
}
fn collection_write(state:State,receiver:v.Value,slots:keyed.Slots,key:v.Value,value:v.Value)->State {
    return keyed.set(slots.data,key,if slots.set {keyed.canonical_key(key)} else {value}).fold(
        fn(data)=>collection_update(state,receiver,data,receiver),fn(error)=>failure(state,error));
}
fn collection_iterator(state:State,receiver:v.Value,set:Bool,kind:u32)->State {
    let cursor=keyed.Iterator{set:set,source:h.identity(receiver),kind:kind,cursor:keyed.cursor()};
    return allocated(state,h.allocate(state.objects,h.Object{..h.empty(),prototype:Some(if set {state.collection_intrinsics.set_iterator} else {state.collection_intrinsics.map_iterator}),collection_iterator:Some(cursor)}));
}
fn collection_method(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>,slots:keyed.Slots)->State {
    let key=arguments.at_or(0,v.Value.Undefined);
    if code==4294967221 || code==4294967211 {return collection_write(state,receiver,slots,key,arguments.at_or(1,v.Value.Undefined));}
    if code==4294967220 {return push(state,keyed.get(slots.data,key).fold(fn(value)=>value,fn(unit)=>v.Value.Undefined));}
    if code==4294967219 || code==4294967210 {return push(state,v.Value.Boolean(keyed.has(slots.data,key)));}
    if code==4294967218 || code==4294967209 {
        let changed=keyed.remove(slots.data,key);
        return collection_update(state,receiver,changed.data,v.Value.Boolean(changed.deleted));
    }
    if code==4294967217 || code==4294967208 {return collection_update(state,receiver,keyed.clear(slots.data),v.Value.Undefined);}
    if code==4294967216 || code==4294967207 {return push(state,v.Value.Number(f64_from_u32(keyed.size(slots.data))));}
    if code==4294967212 || code==4294967204 {
        if !callable(state,key) {return failure(state,c.Failure.Type);}
        return schedule(state,[w.Job{..w.job(137,v.Value.Undefined,v.Value.Undefined,if slots.set {1} else {0},0),arguments:[receiver,key,arguments.at_or(1,v.Value.Undefined)]}]);
    }
    let kind:u32=if code==4294967215 {0} else {if code==4294967213 || code==4294967205 {2} else {1}};
    return collection_iterator(state,receiver,slots.set,kind);
}
fn collection_iterator_value(state:State,receiver:v.Value,cursor:keyed.Iterator,step:keyed.Step)->State {
    let advanced=keyed.Iterator{..cursor,cursor:step.cursor,source:if step.found {cursor.source} else {None}};
    return collections.iterator_update(state.objects,receiver,advanced).fold(fn(objects)=>
        collection_iterator_result(State{..state,objects:objects},cursor,step),fn(error)=>failure(state,error));
}
fn collection_iterator_result(state:State,cursor:keyed.Iterator,step:keyed.Step)->State {
    if !step.found {return iterator_result(state,v.Value.Undefined,true);}
    let value=if cursor.set || cursor.kind==0 {step.key} else {step.value};
    if cursor.kind!=2 {return iterator_result(state,value,false);}
    let pair=object_ops.value_array(state.objects,[step.key,if cursor.set {step.key} else {step.value}]);
    return iterator_result(State{..state,objects:pair.objects},v.Value.Object(pair.id),false);
}
fn collection_iterator_next(state:State,receiver:v.Value,cursor:keyed.Iterator)->State {
    return cursor.source.fold(fn(id)=>collections.slots(state.objects,v.Value.Object(id),cursor.set).fold(
        fn(slots)=>collection_iterator_value(state,receiver,cursor,keyed.next(slots.data,cursor.cursor)),fn(error)=>failure(state,error)),
        fn(unit)=>iterator_result(state,v.Value.Undefined,true));
}
fn collection_native(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>)->State {
    if code==4294967201 {return push(state,receiver);}
    if code==4294967223 || code==4294967222 {return failure(state,c.Failure.Type);}
    if code==4294967200 {return fault(state,c.Failure.Capability);}
    if code==4294967203 || code==4294967202 {return collections.iterator(state.objects,receiver,code==4294967202).fold(fn(cursor)=>collection_iterator_next(state,receiver,cursor),fn(error)=>failure(state,error));}
    return collections.slots(state.objects,receiver,code<=4294967211).fold(
        fn(slots)=>collection_method(program,state,code,receiver,arguments,slots),fn(error)=>failure(state,error));
}
fn collection_construct(program:Program,state:State,job:w.Job,prototype:v.Value,set:Bool)->State {
    let proto=h.identity(prototype).fold(fn(id)=>id,fn(unit)=>if set {state.collection_intrinsics.set_prototype} else {state.collection_intrinsics.map_prototype});
    let allocated=h.allocate(state.objects,h.Object{..h.empty(),prototype:Some(proto),collection:Some(keyed.Slots{set:set,data:keyed.empty()})});
    let ready=State{..state,objects:allocated.objects};
    let target=v.Value.Object(allocated.id);
    let iterable=job.arguments.at_or(0,v.Value.Undefined);
    if v.kind(iterable)<=1 {return push(ready,target);}
    return read_resolved(program,schedule(ready,[w.job(123,target,iterable,if set {1} else {0},0)]),target,h.Key.Text(if set {[97,100,100]} else {[115,101,116]}));
}
fn collection_guard(state:State,job:w.Job,operation:u32)->State {
    let guarded=handle(State{..state,jobs:[w.Job{..job,operation:operation}].concat(state.jobs)},state.pc);
    return State{..guarded,jobs:state.jobs};
}
fn collection_constructor_next(program:Program,state:State,job:w.Job)->State {
    return call_value(program,schedule(state,[w.Job{..job,operation:127}]),job.arguments.at_or(3,v.Value.Undefined),job.arguments.at_or(2,v.Value.Undefined),[]);
}
fn collection_constructor_value(program:Program,state:State,job:w.Job,value:v.Value)->State {
    let guarded=collection_guard(state,job,133);
    if job.a==1 {return call_value(program,schedule(guarded,[w.Job{..job,operation:132}]),job.arguments.at_or(1,v.Value.Undefined),job.arguments.at_or(0,v.Value.Undefined),[value]);}
    if v.kind(value)!=7 {return failure(guarded,c.Failure.Type);}
    return read_resolved(program,schedule(guarded,[w.Job{..job,operation:130,left:value}]),value,h.Key.Text([48]));
}
fn collection_constructor_work(program:Program,state:State,job:w.Job,value:v.Value)->State {
    if job.operation==123 {
        if !callable(state,value) {return failure(state,c.Failure.Type);}
        return read_resolved(program,schedule(state,[w.Job{..job,operation:124,arguments:[job.left,value]}]),job.right,h.Key.Symbol(3));
    }
    if job.operation==124 {return call_value(program,schedule(state,[w.Job{..job,operation:125}]),value,job.right,[]);}
    if job.operation==125 {
        if v.kind(value)!=7 {return failure(state,c.Failure.Type);}
        return read_resolved(program,schedule(state,[w.Job{..job,operation:126,arguments:job.arguments.concat([value])}]),value,h.Key.Text([110,101,120,116]));
    }
    if job.operation==126 {return collection_constructor_next(program,state,w.Job{..job,arguments:job.arguments.concat([value])});}
    if job.operation==127 {
        if v.kind(value)!=7 {return failure(state,c.Failure.Type);}
        return read_resolved(program,schedule(state,[w.Job{..job,operation:128,left:value}]),value,h.Key.Text([100,111,110,101]));
    }
    if job.operation==128 {return if v.truthy(value) {push(state,job.arguments.at_or(0,v.Value.Undefined))} else {
        read_resolved(program,schedule(state,[w.Job{..job,operation:129}]),job.left,h.Key.Text([118,97,108,117,101]))
    };}
    if job.operation==129 {return collection_constructor_value(program,state,job,value);}
    if job.operation==130 {return read_resolved(program,schedule(state,[w.Job{..job,operation:131,third:value}]),job.left,h.Key.Text([49]));}
    if job.operation==131 {return call_value(program,schedule(state,[w.Job{..job,operation:132}]),job.arguments.at_or(1,v.Value.Undefined),job.arguments.at_or(0,v.Value.Undefined),[job.third,value]);}
    return collection_constructor_next(program,drop_handler(state),job);
}
fn collection_close_work(program:Program,state:State,job:w.Job,value:v.Value)->State {
    if job.operation==133 {
        let closing=w.Job{..job,operation:134,left:value};
        let guarded=collection_guard(state,closing,136);
        return read_resolved(program,schedule(guarded,[closing]),job.arguments.at_or(2,v.Value.Undefined),h.Key.Text([114,101,116,117,114,110]));
    }
    if job.operation==136 {return throw_value(state,job.left);}
    if job.operation==134 && v.kind(value)>1 {
        return call_value(program,schedule(state,[w.Job{..job,operation:135}]),value,job.arguments.at_or(2,v.Value.Undefined),[]);
    }
    return throw_value(drop_handler(state),job.left);
}
fn collection_each_next(program:Program,state:State,job:w.Job,slots:keyed.Slots)->State {
    let step=keyed.next(slots.data,keyed.Cursor{index:job.b,done:false});
    if !step.found {return push(state,v.Value.Undefined);}
    return call_value(program,schedule(state,[w.Job{..job,operation:138,b:step.cursor.index}]),job.arguments.at_or(1,v.Value.Undefined),job.arguments.at_or(2,v.Value.Undefined),
        [if slots.set {step.key} else {step.value},step.key,job.arguments.at_or(0,v.Value.Undefined)]);
}
fn collection_work(program:Program,state:State,job:w.Job)->State {
    if job.operation==137 {return collections.slots(state.objects,job.arguments.at_or(0,v.Value.Undefined),job.a==1).fold(fn(slots)=>collection_each_next(program,state,job,slots),fn(error)=>failure(state,error));}
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let value=top(state);let next=pop(state,1);
    if job.operation==138 {return schedule(next,[w.Job{..job,operation:137}]);}
    return if job.operation<=132 {collection_constructor_work(program,next,job,value)} else {collection_close_work(program,next,job,value)};
}

// Map upserts re-read private data after callback execution. The callback may
// insert/delete/reinsert the very key being computed, or clear the entire Map.
fn map_insert(state:State,receiver:v.Value,key:v.Value,value:v.Value)->State {
    return collections.slots(state.objects,receiver,false).fold(fn(slots)=>keyed.set(slots.data,key,value).fold(
        fn(data)=>collection_update(state,receiver,data,value),fn(error)=>failure(state,error)),fn(error)=>failure(state,error));
}
fn map_upsert(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>,slots:keyed.Slots)->State {
    let key=keyed.canonical_key(arguments.at_or(0,v.Value.Undefined));
    let value=arguments.at_or(1,v.Value.Undefined);
    if code==4294967198 && !callable(state,value) {return failure(state,c.Failure.Type);}
    return keyed.get(slots.data,key).fold(fn(found)=>push(state,found),fn(unit)=>
        if code==4294967199 {map_insert(state,receiver,key,value)} else {
            call_value(program,schedule(state,[w.job(139,receiver,key,0,0)]),value,v.Value.Undefined,[key])
        });
}
fn map_extra_native(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>)->State {
    if code==4294967197 {return map_group_start(program,state,arguments.at_or(0,v.Value.Undefined),arguments.at_or(1,v.Value.Undefined));}
    return collections.slots(state.objects,receiver,false).fold(fn(slots)=>map_upsert(program,state,code,receiver,arguments,slots),fn(error)=>failure(state,error));
}
fn map_group_start(program:Program,state:State,items:v.Value,callback:v.Value)->State {
    if v.kind(items)<=1 || !callable(state,callback) {return failure(state,c.Failure.Type);}
    let job=w.Job{..w.job(140,items,v.Value.Number(0f64),0,0),arguments:[v.Value.Undefined,callback],grouping:Some(grouping.empty())};
    return read_resolved(program,schedule(state,[job]),items,h.Key.Symbol(3));
}
fn map_group_next(program:Program,state:State,job:w.Job)->State {
    if !grouping.can_step(array.number(job.right)) {return failure(collection_guard(state,job,133),c.Failure.Type);}
    return call_value(program,schedule(state,[w.Job{..job,operation:143}]),job.arguments.at_or(3,v.Value.Undefined),job.arguments.at_or(2,v.Value.Undefined),[]);
}
fn map_group_result(state:State,job:w.Job)->State {
    return job.grouping.fold(fn(groups)=>collections.grouped_map(state.objects,groups,state.collection_intrinsics.map_prototype).fold(
        fn(result)=>allocated(state,result),fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn map_group_collected(program:Program,state:State,job:w.Job,key:v.Value)->State {
    return job.grouping.fold(fn(groups)=>grouping.append(groups,key,job.third).fold(
        fn(groups)=>map_group_next(program,drop_handler(state),w.Job{..job,grouping:Some(groups),right:v.Value.Number(array.number(job.right)+1f64)}),
        fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn map_group_work(program:Program,state:State,job:w.Job,value:v.Value)->State {
    if job.operation==140 {return call_value(program,schedule(state,[w.Job{..job,operation:141}]),value,job.left,[]);}
    if job.operation==141 {
        if v.kind(value)!=7 {return failure(state,c.Failure.Type);}
        return read_resolved(program,schedule(state,[w.Job{..job,operation:142,arguments:job.arguments.concat([value])}]),value,h.Key.Text([110,101,120,116]));
    }
    if job.operation==142 {return map_group_next(program,state,w.Job{..job,arguments:job.arguments.concat([value])});}
    if job.operation==143 {
        if v.kind(value)!=7 {return failure(state,c.Failure.Type);}
        return read_resolved(program,schedule(state,[w.Job{..job,operation:144,left:value}]),value,h.Key.Text([100,111,110,101]));
    }
    if job.operation==144 {return if v.truthy(value) {map_group_result(state,job)} else {
        read_resolved(program,schedule(state,[w.Job{..job,operation:145}]),job.left,h.Key.Text([118,97,108,117,101]))
    };}
    if job.operation==145 {
        let guarded=collection_guard(state,job,133);
        return call_value(program,schedule(guarded,[w.Job{..job,operation:146,third:value}]),job.arguments.at_or(1,v.Value.Undefined),v.Value.Undefined,[value,job.right]);
    }
    return map_group_collected(program,state,job,value);
}
fn map_extra_work(program:Program,state:State,job:w.Job)->State {
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let value=top(state);let next=pop(state,1);
    return if job.operation==139 {map_insert(next,job.left,job.right,value)} else {map_group_work(program,next,job,value)};
}

// instanceof observes @@hasInstance first. OrdinaryHasInstance also underlies
// Function.prototype[@@hasInstance], including bound-target delegation.
fn instance_operator(program:Program,state:State,value:v.Value,target:v.Value)->State {
    if v.kind(target)!=7 {return failure(state,c.Failure.Type);}
    return read_resolved(program,schedule(state,[w.job(147,value,target,0,0)]),target,h.Key.Symbol(2));
}
fn ordinary_has_instance(program:Program,state:State,target:v.Value,value:v.Value)->State {
    if !callable(state,target) {return push(state,v.Value.Boolean(false));}
    return h.identity(target).fold(fn(id)=>h.object(state.objects,id).fold(fn(object)=>object.bound.fold(
        fn(bound)=>instance_operator(program,state,value,bound.target),fn(unit)=>ordinary_instance_prototype(program,state,target,value)),fn(error)=>failure(state,error)),fn(unit)=>fault(state,c.Failure.InvalidState));
}
fn ordinary_instance_prototype(program:Program,state:State,target:v.Value,value:v.Value)->State {
    if v.kind(value)!=7 {return push(state,v.Value.Boolean(false));}
    return read_resolved(program,schedule(state,[w.job(149,value,v.Value.Undefined,0,0)]),target,h.Key.Text([112,114,111,116,111,116,121,112,101]));
}
fn instance_parent(state:State,value:v.Value,prototype:v.Value,depth:u32)->State {
    if depth>=length(state.objects) {return fault(state,c.Failure.InvalidState);}
    return h.parent(state.objects,value).fold(fn(parent)=>schedule(state,[w.job(150,parent,prototype,depth+1,0)]),fn(error)=>failure(state,error));
}
fn instance_walk(state:State,job:w.Job)->State {
    if v.kind(job.left)==1 {return push(state,v.Value.Boolean(false));}
    if job.left==job.right {return push(state,v.Value.Boolean(true));}
    return instance_parent(state,job.left,job.right,job.a);
}
fn instance_work(program:Program,state:State,job:w.Job)->State {
    if job.operation==150 {return instance_walk(state,job);}
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    let value=top(state);let next=pop(state,1);
    if job.operation==148 {return push(next,v.Value.Boolean(v.truthy(value)));}
    if job.operation==149 {return if v.kind(value)!=7 {failure(next,c.Failure.Type)} else {instance_parent(next,job.left,value,0)};}
    if v.kind(value)<=1 {
        return if !callable(next,job.right) {failure(next,c.Failure.Type)} else {ordinary_has_instance(program,next,job.right,job.left)};
    }
    return call_value(program,schedule(next,[w.job(148,v.Value.Undefined,v.Value.Undefined,0,0)]),value,job.right,[job.left]);
}

fn set_operation_job(operation:u32,context:set_operation.State)->w.Job {
    return w.Job{..w.job(operation,v.Value.Undefined,v.Value.Undefined,0,0),set_operation:Some(context)};
}
fn set_operation_start(program:Program,state:State,mode:u32,receiver:v.Value,other:v.Value)->State {
    return collections.slots(state.objects,receiver,true).fold(fn(slots)=>
        if v.kind(other)!=7 {failure(state,c.Failure.Type)} else {
            read_resolved(program,schedule(state,[set_operation_job(151,set_operation.empty(mode,receiver,other))]),other,h.Key.Text([115,105,122,101]))
        },fn(error)=>failure(state,error));
}
fn set_operation_size(program:Program,state:State,context:set_operation.State,converted:c.Evaluation)->State {
    return converted.failure.fold(fn(error)=>failure(state,error),fn(unit)=>set_operation_size_ready(program,state,context,array.number(converted.value)));
}
fn set_operation_size_ready(program:Program,state:State,context:set_operation.State,size:f64)->State {
    if is_nan(size) {return failure(state,c.Failure.Type);}
    let integral=if is_finite(size) {trunc(size)} else {size};
    if integral<0f64 {return failure(state,c.Failure.Range);}
    return read_resolved(program,schedule(state,[set_operation_job(153,set_operation.State{..context,size:integral})]),context.other,h.Key.Text([104,97,115]));
}
fn set_operation_finish(state:State,context:set_operation.State)->State {
    if set_operation.query(context.mode) {return push(state,v.Value.Boolean(true));}
    return allocated(state,h.allocate(state.objects,h.Object{..h.empty(),prototype:Some(state.collection_intrinsics.set_prototype),collection:Some(keyed.Slots{set:true,data:context.data})}));
}
fn set_operation_begin(program:Program,state:State,context:set_operation.State,data:keyed.Data)->State {
    return set_operation.early(context,data).fold(fn(result)=>push(state,v.Value.Boolean(result)),fn(unit)=>set_operation_begin_ready(program,state,context,data));
}
fn set_operation_begin_ready(program:Program,state:State,context:set_operation.State,data:keyed.Data)->State {
    let context=set_operation.State{..context,data:if set_operation.copy_before_iterator(context.mode) {data} else {keyed.empty()}};
    return if set_operation.uses_has(context,data) {schedule(state,[set_operation_job(157,context)])} else {
        call_value(program,schedule(state,[set_operation_job(155,context)]),context.keys,context.other,[])
    };
}
fn set_operation_has_next(program:Program,state:State,context:set_operation.State,current:keyed.Data)->State {
    let step=keyed.next(set_operation.has_source(context,current),keyed.Cursor{index:context.index,done:false});
    if !step.found {return set_operation_finish(state,context);}
    let context=set_operation.State{..context,index:step.cursor.index,candidate:step.key};
    return call_value(program,schedule(state,[set_operation_job(158,context)]),context.has,context.other,[step.key]);
}
fn set_operation_next(program:Program,state:State,context:set_operation.State)->State {
    return call_value(program,schedule(state,[set_operation_job(160,context)]),context.next,context.iterator,[]);
}
fn set_operation_key(program:Program,state:State,context:set_operation.State,current:keyed.Data,value:v.Value)->State {
    if set_operation.key_short_circuit(context.mode,keyed.has(current,value)) {
        return read_resolved(program,schedule(state,[set_operation_job(163,context)]),context.iterator,h.Key.Text([114,101,116,117,114,110]));
    }
    return set_operation.after_key(context,current,value).fold(fn(context)=>schedule(state,[set_operation_job(159,context)]),fn(error)=>failure(state,error));
}
fn set_operation_keys_work(program:Program,state:State,job:w.Job,context:set_operation.State,value:v.Value)->State {
    if job.operation==155 {
        if v.kind(value)!=7 {return failure(state,c.Failure.Type);}
        let context=set_operation.State{..context,iterator:value};
        return read_resolved(program,schedule(state,[set_operation_job(156,context)]),value,h.Key.Text([110,101,120,116]));
    }
    if job.operation==156 {
        return collections.slots(state.objects,context.receiver,true).fold(fn(slots)=>set_operation_next(program,state,
            set_operation.State{..context,next:value,data:if set_operation.copy_after_iterator(context.mode) {slots.data} else {context.data}}),fn(error)=>failure(state,error));
    }
    if job.operation==160 {
        if v.kind(value)!=7 {return failure(state,c.Failure.Type);}
        return read_resolved(program,schedule(state,[w.Job{..job,operation:161,left:value}]),value,h.Key.Text([100,111,110,101]));
    }
    if job.operation==161 {return if v.truthy(value) {set_operation_finish(state,context)} else {
        read_resolved(program,schedule(state,[set_operation_job(162,context)]),job.left,h.Key.Text([118,97,108,117,101]))
    };}
    if job.operation==162 {return collections.slots(state.objects,context.receiver,true).fold(fn(slots)=>set_operation_key(program,state,context,slots.data,value),fn(error)=>failure(state,error));}
    if job.operation==163 {
        if v.kind(value)<=1 {return push(state,v.Value.Boolean(false));}
        return call_value(program,schedule(state,[set_operation_job(164,context)]),value,context.iterator,[]);
    }
    return if v.kind(value)!=7 {failure(state,c.Failure.Type)} else {push(state,v.Value.Boolean(false))};
}
fn set_operation_value_work(program:Program,state:State,job:w.Job,context:set_operation.State,value:v.Value)->State {
    if job.operation==151 {return primitive(program,schedule(state,[set_operation_job(152,context)]),value,1);}
    if job.operation==152 {return set_operation_size(program,state,context,operations.to_number(value));}
    if job.operation==153 {
        if !callable(state,value) {return failure(state,c.Failure.Type);}
        return read_resolved(program,schedule(state,[set_operation_job(154,set_operation.State{..context,has:value})]),context.other,h.Key.Text([107,101,121,115]));
    }
    if job.operation==154 {
        if !callable(state,value) {return failure(state,c.Failure.Type);}
        return collections.slots(state.objects,context.receiver,true).fold(fn(slots)=>set_operation_begin(program,state,set_operation.State{..context,keys:value},slots.data),fn(error)=>failure(state,error));
    }
    if job.operation==158 {
        if set_operation.has_short_circuit(context.mode,v.truthy(value)) {return push(state,v.Value.Boolean(false));}
        return set_operation.after_has(context,v.truthy(value)).fold(fn(context)=>schedule(state,[set_operation_job(157,context)]),fn(error)=>failure(state,error));
    }
    return set_operation_keys_work(program,state,job,context,value);
}
fn set_operation_context_work(program:Program,state:State,job:w.Job,context:set_operation.State)->State {
    if job.operation==157 {return collections.slots(state.objects,context.receiver,true).fold(fn(slots)=>set_operation_has_next(program,state,context,slots.data),fn(error)=>failure(state,error));}
    if job.operation==159 {return set_operation_next(program,state,context);}
    if length(state.stack)==0 {return fault(state,c.Failure.InvalidState);}
    return set_operation_value_work(program,pop(state,1),job,context,top(state));
}
fn set_operation_work(program:Program,state:State,job:w.Job)->State {
    return job.set_operation.fold(fn(context)=>set_operation_context_work(program,state,job,context),fn(unit)=>fault(state,c.Failure.InvalidState));
}

// Weak collection slots are stored separately from strong collection data.
// The future collector must trace this store as ephemerons. Ordinary API
// execution here supplies no weak reclamation/finalization guarantee.
fn weak_store_result(state:State,store:weak_collections.Store,value:v.Value)->State {
    return push(State{..state,weak_store:store},value);
}
fn weak_write(state:State,slots:weak_collections.Slots,key:v.Value,value:v.Value,result:v.Value)->State {
    return weak_collections.insert(state.weak_store,slots,key,value,state.symbols).fold(
        fn(store)=>weak_store_result(state,store,result),fn(error)=>failure(state,error));
}
fn weak_removed(state:State,slots:weak_collections.Slots,key:v.Value)->State {
    return weak_collections.remove(state.weak_store,slots,key).fold(
        fn(changed)=>weak_store_result(state,changed.store,v.Value.Boolean(changed.deleted)),fn(error)=>failure(state,error));
}
fn weak_upsert(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>,slots:weak_collections.Slots)->State {
    let key=arguments.at_or(0,v.Value.Undefined);let value=arguments.at_or(1,v.Value.Undefined);
    if !weak_collections.eligible(state.symbols,key) {return failure(state,c.Failure.Type);}
    if code==4294967181 && !callable(state,value) {return failure(state,c.Failure.Type);}
    return keyed.get(slots.data,key).fold(fn(found)=>push(state,found),fn(unit)=>
        if code==4294967182 {weak_write(state,slots,key,value,value)} else {
            call_value(program,schedule(state,[w.job(165,receiver,key,0,0)]),value,v.Value.Undefined,[key])
        });
}
fn weak_method(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>,slots:weak_collections.Slots)->State {
    let key=arguments.at_or(0,v.Value.Undefined);
    if code==4294967184 || code==4294967178 {return weak_write(state,slots,key,arguments.at_or(1,v.Value.Undefined),receiver);}
    if code==4294967182 || code==4294967181 {return weak_upsert(program,state,code,receiver,arguments,slots);}
    let eligible=weak_collections.eligible(state.symbols,key);
    if code==4294967185 {return push(state,if eligible {keyed.get(slots.data,key).fold(fn(value)=>value,fn(unit)=>v.Value.Undefined)} else {v.Value.Undefined});}
    if code==4294967183 || code==4294967179 {return push(state,v.Value.Boolean(eligible && keyed.has(slots.data,key)));}
    return if eligible {weak_removed(state,slots,key)} else {push(state,v.Value.Boolean(false))};
}
fn weak_native(program:Program,state:State,code:u32,receiver:v.Value,arguments:List<v.Value>)->State {
    if code==4294967188 || code==4294967187 {return failure(state,c.Failure.Type);}
    return weak_collections.slots(state.weak_store,receiver,code<=4294967180).fold(
        fn(slots)=>weak_method(program,state,code,receiver,arguments,slots),fn(error)=>failure(state,error));
}
fn weak_upsert_complete(state:State,job:w.Job,value:v.Value)->State {
    return weak_collections.slots(state.weak_store,job.left,false).fold(
        fn(slots)=>weak_write(state,slots,job.right,value,value),fn(error)=>failure(state,error));
}
fn weak_upsert_work(state:State,job:w.Job)->State {
    return if length(state.stack)==0 {fault(state,c.Failure.InvalidState)} else {weak_upsert_complete(pop(state,1),job,top(state))};
}
fn weak_construct_registered(program:Program,state:State,job:w.Job,set:Bool,target:v.Value,store:weak_collections.Store)->State {
    let ready=State{..state,weak_store:store};let iterable=job.arguments.at_or(0,v.Value.Undefined);
    if v.kind(iterable)<=1 {return push(ready,target);}
    return read_resolved(program,schedule(ready,[w.job(123,target,iterable,if set {1} else {0},0)]),target,h.Key.Text(if set {[97,100,100]} else {[115,101,116]}));
}
fn weak_construct(program:Program,state:State,job:w.Job,prototype:v.Value,set:Bool)->State {
    let proto=h.identity(prototype).fold(fn(id)=>id,fn(unit)=>if set {state.weak_intrinsics.set_prototype} else {state.weak_intrinsics.map_prototype});
    let created=h.allocate(state.objects,h.Object{..h.empty(),prototype:Some(proto)});
    let next=State{..state,objects:created.objects};
    return weak_collections.register(state.weak_store,created.id,set).fold(
        fn(store)=>weak_construct_registered(program,next,job,set,v.Value.Object(created.id),store),fn(error)=>failure(next,error));
}
