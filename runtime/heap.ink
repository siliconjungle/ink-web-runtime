module Ink.Web.Heap;
import "value.ink" as v;
import "completion.ink" as c;
import "text.ink" as text;
import "number.ink" as number;
import "environment.ink" as e;
import "bound.ink" as bound;
import "iterator.ink" as iterators;
import "iteration-record.ink" as iteration_records;
import "enumeration.ink" as enumeration;
import "keyed-collection.ink" as keyed;

enum Key { Text(List<u32>), Symbol(u64), }
record Closure { function:u32, environment:u32, lexical_this:Option<u32>, lexical_new_target:Option<v.Value>, class_constructor:Bool, derived_constructor:Bool, object:u64, home:Option<u64>, }
record Property { key:Key, value:v.Value, writable:Bool, enumerable:Bool, configurable:Bool,
    accessor:Bool, getter:v.Value, setter:v.Value, reserved:Bool, live:Option<e.Reference>, }
record ClassElement { key:Option<Key>, initializer:v.Value, }
record Object { instance_elements:List<ClassElement>, static_elements:List<ClassElement>, prototype:Option<u64>, extensible:Bool, properties:List<Property>, call:Option<Closure>, boxed:Option<v.Value>, error:Bool, array_exotic:Bool, module_namespace:Bool, bound:Option<bound.Function>, iterator:Option<iterators.Cursor>, iteration:Option<iteration_records.Record>, enumeration:Option<enumeration.Cursor>, arguments_object:Bool, collection:Option<keyed.Slots>, collection_iterator:Option<keyed.Iterator>, }
record Allocated { objects:List<Object>, id:u64, }
record Find { index:u32, found:Option<Property>, slot:Option<u32>, }
record Lookup { current:Option<u64>, found:Option<Property>, failure:Option<c.Failure>, }
record Mutation { objects:List<Object>, failure:Option<c.Failure>, }
record Assignment { objects:List<Object>, setter:Option<v.Value>, failure:Option<c.Failure>, }
record Index { value:u64, valid:Bool, }

fn empty()->Object { return Object{instance_elements:[],static_elements:[],prototype:None,extensible:true,properties:[],call:None,boxed:None,error:false,array_exotic:false,module_namespace:false,bound:None,iterator:None,iteration:None,enumeration:None,arguments_object:false,collection:None,collection_iterator:None}; }
fn array_object(size:u32,prototype:u64)->Object {
    return Object{..empty(),prototype:Some(prototype),array_exotic:true,properties:[property([108,101,110,103,116,104],v.Value.Number(f64_from_u32(size)),true,false,false)]};
}
fn array(objects:List<Object>,size:u32)->Allocated {return allocate(objects,array_object(size,12));}
fn data(key:Key,value:v.Value,writable:Bool,enumerable:Bool,configurable:Bool)->Property {
    return Property{key:key,value:value,writable:writable,enumerable:enumerable,configurable:configurable,
        accessor:false,getter:v.Value.Undefined,setter:v.Value.Undefined,reserved:false,live:None};
}
fn property(key:List<u32>,value:v.Value,writable:Bool,enumerable:Bool,configurable:Bool)->Property {
    return data(Key.Text(key),value,writable,enumerable,configurable);
}
fn accessor(key:Key,getter:v.Value,setter:v.Value)->Property {
    return Property{..data(key,v.Value.Undefined,false,true,true),accessor:true,getter:getter,setter:setter};
}
fn error_prototype(name:List<u32>)->Object {
    return Object{..empty(),prototype:Some(2),properties:[
        property([110,97,109,101],v.Value.Text(name),true,false,true),
        property([109,101,115,115,97,103,101],v.Value.Text([]),true,false,true)]};
}
fn native(objects:List<Object>,owner:u64,name:List<u32>,arity:u32,code:u32)->List<Object> {
    let allocated=allocate(objects,Object{..empty(),prototype:Some(1),call:Some(Closure{function:code,environment:0,lexical_this:None,lexical_new_target:None,class_constructor:false,derived_constructor:false,object:word_widen_u32_to_u64(length(objects)),home:None}),properties:[
        property([110,97,109,101],v.Value.Text(name),false,false,true),
        property([108,101,110,103,116,104],v.Value.Number(f64_from_u32(arity)),false,false,true)]});
    return define(allocated.objects,owner,property(name,v.Value.Object(allocated.id),true,false,true)).objects;
}
fn initial()->List<Object> {
    let base=[
        empty(),
        Object{..empty(),prototype:Some(0),call:Some(Closure{function:4294967295,environment:0,lexical_this:None,lexical_new_target:None,class_constructor:false,derived_constructor:false,object:1,home:None}),properties:[
            property([110,97,109,101],v.Value.Text([]),false,false,true),property([108,101,110,103,116,104],v.Value.Number(0f64),false,false,true)]},
        Object{..empty(),prototype:Some(0),properties:[property([110,97,109,101],v.Value.Text([69,114,114,111,114]),true,false,true),
            property([109,101,115,115,97,103,101],v.Value.Text([]),true,false,true)]},
        error_prototype([84,121,112,101,69,114,114,111,114]),error_prototype([82,101,102,101,114,101,110,99,101,69,114,114,111,114]),
        error_prototype([82,97,110,103,101,69,114,114,111,114]),error_prototype([83,121,110,116,97,120,69,114,114,111,114]),
        Object{..empty(),prototype:Some(0),boxed:Some(v.Value.Boolean(false))},
        Object{..empty(),prototype:Some(0),boxed:Some(v.Value.Number(0f64))},
        Object{..empty(),prototype:Some(0),boxed:Some(v.Value.Text([]))},
        Object{..empty(),prototype:Some(0)},Object{..empty(),prototype:Some(0)},array_object(0,0)
    ];
    let called=native(base,1,[99,97,108,108],1,4294967294);
    let value=native(called,0,[118,97,108,117,101,79,102],0,4294967293);
    let string=native(value,0,[116,111,83,116,114,105,110,103],0,4294967292);
    let own=native(string,0,[104,97,115,79,119,110,80,114,111,112,101,114,116,121],1,4294967291);
    let enumerable=native(own,0,[112,114,111,112,101,114,116,121,73,115,69,110,117,109,101,114,97,98,108,101],1,4294967290);
    let prototype=native(enumerable,0,[105,115,80,114,111,116,111,116,121,112,101,79,102],1,4294967288);
    let pushed=native(prototype,12,[112,117,115,104],1,4294967287);
    let popped=native(pushed,12,[112,111,112],0,4294967286);
    let joined=native(popped,12,[106,111,105,110],1,4294967285);
    return native(joined,12,[116,111,83,116,114,105,110,103],0,4294967284);
}
fn object(objects:List<Object>,id:u64)->Result<Object,c.Failure> {
    return if id>=word_widen_u32_to_u64(length(objects)) {Err(c.Failure.InvalidState)} else {Ok(objects.at_or(word_narrow_u64_to_u32(id),empty()))};
}
fn allocate(objects:List<Object>,value:Object)->Allocated {
    return Allocated{objects:objects.concat([value]),id:word_widen_u32_to_u64(length(objects))};
}
fn identity(value:v.Value)->Option<u64> {return match value {
    v.Value.Object(id)=>Some(id),v.Value.Undefined=>None,v.Value.Null=>None,v.Value.Boolean(b)=>None,v.Value.Number(n)=>None,v.Value.BigInteger(n)=>None,v.Value.Text(s)=>None,v.Value.Symbol(id)=>None,
};}
fn parent(objects:List<Object>,value:v.Value)->Result<v.Value,c.Failure> {
    return identity(value).fold(fn(id)=>object(objects,id).fold(fn(o)=>Ok(o.prototype.fold(fn(id)=>v.Value.Object(id),fn(unit)=>v.Value.Null)),fn(error)=>Err(error)),fn(unit)=>Err(c.Failure.Type));
}
fn set_home(objects:List<Object>,value:v.Value,owner:v.Value)->Mutation {
    return identity(value).fold(fn(id)=>identity(owner).fold(fn(home)=>object(objects,id).fold(fn(o)=>o.call.fold(fn(closure)=>
        Mutation{objects:replace(objects,id,Object{..o,call:Some(Closure{..closure,home:Some(home)})}),failure:None},fn(unit)=>reject(objects,c.Failure.InvalidState)),fn(error)=>reject(objects,error)),fn(unit)=>reject(objects,c.Failure.InvalidState)),fn(unit)=>reject(objects,c.Failure.InvalidState));
}
fn literal(objects:List<Object>)->Allocated { return allocate(objects,Object{..empty(),prototype:Some(0)}); }
fn function(objects:List<Object>,code:u32,environment:u32,name:List<u32>,arity:u32,arrow:Bool,constructable:Bool,this_id:u32,new_target:v.Value)->Allocated {
    let id=word_widen_u32_to_u64(length(objects));
    let properties=[property([110,97,109,101],v.Value.Text(name),false,false,true),property([108,101,110,103,116,104],v.Value.Number(f64_from_u32(arity)),false,false,true)];
    let properties=if constructable {properties.concat([property([112,114,111,116,111,116,121,112,101],v.Value.Object(id+1),true,false,false)])} else {properties};
    let value=Object{..empty(),prototype:Some(1),properties:properties,call:Some(Closure{function:code,environment:environment,lexical_this:if arrow {Some(this_id)} else {None},lexical_new_target:if arrow {Some(new_target)} else {None},class_constructor:false,derived_constructor:false,object:id,home:None})};
    let instance=Object{..empty(),prototype:Some(0),properties:[property([99,111,110,115,116,114,117,99,116,111,114],v.Value.Object(id),true,false,true)]};
    return Allocated{objects:if constructable {objects.concat([value,instance])} else {objects.concat([value])},id:id};
}
fn error(objects:List<Object>,failure:c.Failure)->Allocated {
    let prototype=match failure {c.Failure.Type=>3,c.Failure.Reference=>4,c.Failure.Range=>5,c.Failure.Syntax=>6,c.Failure.Capability=>2,c.Failure.InvalidState=>2};
    return allocate(objects,Object{..empty(),prototype:Some(prototype),error:true});
}
fn find_step(properties:List<Property>,key:Key,state:Find)->Find {
    let item=properties.at_or(state.index,data(Key.Text([]),v.Value.Undefined,false,false,false));
    return Find{index:state.index+1,found:if item.key==key {Some(item)} else {None},slot:if item.key==key {Some(state.index)} else {None}};
}
fn find(properties:List<Property>,key:Key)->Find {
    return repeat_until(length(properties),Find{index:0,found:None,slot:None},fn(state)=>state.found.fold(fn(item)=>true,fn(unit)=>false),
        fn(index)=>fn(state)=>find_step(properties,key,state));
}
fn own(properties:List<Property>,key:Key)->Option<Property> { return find(properties,key).found; }
fn text_key(key:Key)->List<u32> {return match key {Key.Text(s)=>s,Key.Symbol(id)=>[]};}
fn named(key:Key,name:List<u32>)->Bool {return match key {Key.Text(s)=>s==name,Key.Symbol(id)=>false};}
fn index_step(unit:u32,state:Index)->Index {
    return Index{value:if state.valid && state.value<4294967296 {state.value*10+word_widen_u32_to_u64(unit-48)} else {state.value},
        valid:state.valid && unit>=48 && unit<=57 && state.value<4294967296};
}
fn index(key:Key)->Option<u32> {
    let key_text=text_key(key);
    let result=foldl(key_text,Index{value:0,valid:length(key_text)>0 && (length(key_text)==1 || key_text.at_or(0,0)!=48)},fn(unit)=>fn(state)=>index_step(unit,state));
    return if result.valid && result.value<4294967296 {Some(word_narrow_u64_to_u32(result.value))} else {None};
}
// Array indices exclude 2^32-1; string indices and ordinary properties do not.
fn array_index(key:Key)->Option<u32> {return index(key).fold(fn(i)=>if i<4294967295 {Some(i)} else {None},fn(unit)=>None);}
fn array_size(value:Object)->u32 {
    return own(value.properties,Key.Text([108,101,110,103,116,104])).fold(fn(p)=>match p.value {
        v.Value.Number(n)=>number.uint32(n),v.Value.Undefined=>0,v.Value.Null=>0,v.Value.Boolean(b)=>0,v.Value.Text(s)=>0,
        v.Value.BigInteger(n)=>0,v.Value.Symbol(id)=>0,v.Value.Object(id)=>0,
    },fn(unit)=>0);
}
fn array_writable(value:Object)->Bool {return own(value.properties,Key.Text([108,101,110,103,116,104])).fold(fn(p)=>p.writable,fn(unit)=>false);}
fn is_array(objects:List<Object>,value:v.Value)->Bool {return match value {
    v.Value.Object(id)=>object(objects,id).fold(fn(o)=>o.array_exotic,fn(error)=>false),v.Value.Undefined=>false,v.Value.Null=>false,
    v.Value.Boolean(b)=>false,v.Value.Number(n)=>false,v.Value.BigInteger(n)=>false,v.Value.Text(s)=>false,v.Value.Symbol(id)=>false,
};}
fn string_own(value:List<u32>,key:Key)->Option<Property> {
    if named(key,[108,101,110,103,116,104]) {return Some(data(key,v.Value.Number(f64_from_u32(length(value))),false,false,false));}
    return index(key).fold(fn(index)=>if index<length(value) {Some(data(key,v.string_at(value,index),false,true,false))} else {None},fn(unit)=>None);
}
fn own_object(value:Object,key:Key)->Option<Property> {
    let virtual:Option<Property>=value.boxed.fold(fn(box)=>match box {
        v.Value.Text(s)=>string_own(s,key),v.Value.Undefined=>None,v.Value.Null=>None,v.Value.Boolean(b)=>None,
        v.Value.Number(n)=>None,v.Value.BigInteger(n)=>None,v.Value.Symbol(id)=>None,v.Value.Object(id)=>None,
    },fn(unit)=>None);
    return virtual.fold(fn(item)=>Some(item),fn(unit)=>own(value.properties,key));
}
fn listed(key:Key,names:List<String>)->Bool {
    return foldl(names,false,fn(name)=>fn(found)=>found || named(key,text.code_units(name)));
}
// String-key metadata is shared with private enumeration. Reserved values
// still reject unsupported calls/reflection; their non-enumerability is known.
fn reserved_names(id:u64)->List<String> {
    if id==1 {return ["constructor","toString","caller","arguments"];}
    if id==8 {return ["constructor","toString","toLocaleString","toFixed","toExponential","toPrecision","valueOf"];}
    if id==9 {return ["constructor","anchor","at","big","blink","bold","charAt","charCodeAt","codePointAt","concat","endsWith","fixed","fontcolor","fontsize","includes","indexOf","isWellFormed","italics","lastIndexOf","link","localeCompare","match","matchAll","normalize","padEnd","padStart","repeat","replace","replaceAll","search","slice","small","split","startsWith","strike","sub","substr","substring","sup","toLocaleLowerCase","toLocaleUpperCase","toLowerCase","toString","toUpperCase","toWellFormed","trim","trimEnd","trimLeft","trimRight","trimStart","valueOf"];}
    if id==12 {return ["constructor","at","concat","copyWithin","entries","every","fill","filter","find","findIndex","findLast","findLastIndex","flat","flatMap","forEach","includes","indexOf","keys","lastIndexOf","map","reduce","reduceRight","reverse","shift","slice","some","sort","splice","toLocaleString","toReversed","toSorted","toSpliced","unshift","values","with"];}
    if id==2 {return ["constructor","toString"];}
    if id>=3 && id<=6 {return ["constructor"];}
    if id==7 || id==10 {return ["constructor","toString","valueOf"];}
    return [];
}
fn reserved(id:u64,key:Key)->Bool {
    if id==0 || id==11 {return false;}
    if (id==9 || id==12) && key==Key.Symbol(3) {return false;}
    if id==12 && listed(key,["keys","values","entries"]) {return false;}
    return listed(key,reserved_names(id)) || (id==1 && key==Key.Symbol(2)) || ((id==7 || id==10) && key==Key.Symbol(0)) || (id==12 && key==Key.Symbol(4));
}
fn own_at_value(value:Object,id:u64,key:Key)->Option<Property> {
    return own_object(value,key).fold(fn(item)=>Some(item),fn(unit)=>
        if reserved(id,key) {Some(Property{..data(key,v.Value.Undefined,true,false,true),reserved:true})} else {None});
}
fn own_at(objects:List<Object>,id:u64,key:Key)->Result<Option<Property>,c.Failure> {
    return object(objects,id).fold(fn(value)=>Ok(own_at_value(value,id,key)),fn(error)=>Err(error));
}
fn lookup_at(objects:List<Object>,id:u64,key:Key)->Lookup {
    return object(objects,id).fold(fn(item)=>Lookup{current:item.prototype,found:own_at_value(item,id,key),failure:None},
        fn(error)=>Lookup{current:None,found:None,failure:Some(error)});
}
fn lookup_step(objects:List<Object>,key:Key,state:Lookup)->Lookup {return state.current.fold(fn(id)=>lookup_at(objects,id,key),fn(unit)=>state);}
fn lookup(objects:List<Object>,id:u64,key:Key)->Result<Option<Property>,c.Failure> {
    let state=repeat_until(length(objects),Lookup{current:Some(id),found:None,failure:None},
        fn(state)=>state.current.fold(fn(id)=>false,fn(unit)=>true) || state.found.fold(fn(item)=>true,fn(unit)=>false) || state.failure.fold(fn(f)=>true,fn(unit)=>false),
        fn(index)=>fn(state)=>lookup_step(objects,key,state));
    return state.failure.fold(fn(error)=>Err(error),fn(unit)=>
        if state.current.fold(fn(id)=>true,fn(unit)=>false) && !state.found.fold(fn(item)=>true,fn(unit)=>false) {Err(c.Failure.InvalidState)} else {Ok(state.found)});
}
fn get(objects:List<Object>,id:u64,key:List<u32>)->Result<v.Value,c.Failure> {
    return lookup(objects,id,Key.Text(key)).fold(fn(found)=>found.fold(fn(item)=>
        if item.reserved || item.accessor || item.live!=None {Err(c.Failure.Capability)} else {Ok(item.value)},fn(unit)=>Ok(v.Value.Undefined)),fn(error)=>Err(error));
}
// [[Set]] dispatch stops at a namespace even if that namespace has no own key.
// A flattened ordinary descriptor lookup would incorrectly allow shadowing it.
fn set_lookup_at(objects:List<Object>,id:u64,key:Key)->Lookup {
    return object(objects,id).fold(fn(item)=>if item.module_namespace {
        Lookup{current:None,found:None,failure:Some(c.Failure.Type)}
    } else {Lookup{current:item.prototype,found:own_at_value(item,id,key),failure:None}},
        fn(error)=>Lookup{current:None,found:None,failure:Some(error)});
}
fn set_lookup_step(objects:List<Object>,key:Key,state:Lookup)->Lookup {return state.current.fold(fn(id)=>set_lookup_at(objects,id,key),fn(unit)=>state);}
fn set_lookup(objects:List<Object>,id:u64,key:Key)->Result<Option<Property>,c.Failure> {
    let state=repeat_until(length(objects),Lookup{current:Some(id),found:None,failure:None},
        fn(state)=>state.current==None || state.found!=None || state.failure!=None,
        fn(index)=>fn(state)=>set_lookup_step(objects,key,state));
    return state.failure.fold(fn(error)=>Err(error),fn(unit)=>
        if state.current!=None && state.found==None {Err(c.Failure.InvalidState)} else {Ok(state.found)});
}
fn set_descriptor(objects:List<Object>,base:v.Value,key:Key)->Result<Option<Property>,c.Failure> {
    return match base {
        v.Value.Object(id)=>set_lookup(objects,id,key),v.Value.Undefined=>Err(c.Failure.Type),v.Value.Null=>Err(c.Failure.Type),
        v.Value.Boolean(b)=>descriptor(objects,base,key),v.Value.Number(n)=>descriptor(objects,base,key),v.Value.BigInteger(n)=>descriptor(objects,base,key),
        v.Value.Text(s)=>descriptor(objects,base,key),v.Value.Symbol(id)=>descriptor(objects,base,key),
    };
}
fn replace(objects:List<Object>,id:u64,value:Object)->List<Object> {return buffer(objects).set(word_narrow_u64_to_u32(id),value).freeze();}
fn reject(objects:List<Object>,error:c.Failure)->Mutation {return Mutation{objects:objects,failure:Some(error)};}
fn define_at(objects:List<Object>,id:u64,value:Object,item:Property)->Mutation {
    let found=find(value.properties,item.key);
    let properties=found.slot.fold(fn(slot)=>buffer(value.properties).set(slot,item).freeze(),fn(unit)=>value.properties.concat([item]));
    let previous=found.found.fold(fn(item)=>item.configurable,fn(unit)=>value.extensible);
    return if previous {Mutation{objects:replace(objects,id,Object{..value,properties:properties}),failure:None}} else {reject(objects,c.Failure.Type)};
}
fn define(objects:List<Object>,id:u64,item:Property)->Mutation {
    return object(objects,id).fold(fn(value)=>if value.module_namespace {reject(objects,c.Failure.Capability)} else {
        if value.array_exotic {array_define(objects,id,value,item)} else {define_at(objects,id,value,item)}},fn(error)=>reject(objects,error));
}
fn write_own(objects:List<Object>,id:u64,value:Object,key:Key,assigned:v.Value)->Mutation {
    let current=own_object(value,key);
    let found=current.fold(fn(item)=>item,fn(unit)=>data(key,v.Value.Undefined,true,true,true));
    let permitted=!value.module_namespace && current.fold(fn(item)=>!item.accessor && item.writable && !item.reserved,fn(unit)=>value.extensible);
    let replacement=Property{..found,value:assigned};
    let slot=find(value.properties,key).slot;
    let properties=slot.fold(fn(index)=>buffer(value.properties).set(index,replacement).freeze(),fn(unit)=>value.properties.concat([replacement]));
    return if permitted {Mutation{objects:replace(objects,id,Object{..value,properties:properties}),failure:None}} else {reject(objects,c.Failure.Type)};
}
fn write(objects:List<Object>,id:u64,key:Key,value:v.Value)->Mutation {
    return object(objects,id).fold(fn(object)=>if object.array_exotic {array_write(objects,id,object,key,value)} else {write_own(objects,id,object,key,value)},fn(error)=>reject(objects,error));
}

fn replace_length(value:Object,size:u32,writable:Bool)->Object {
    let key=Key.Text([108,101,110,103,116,104]);
    let properties=value.properties.map(fn(p)=>if p.key==key {Property{..p,value:v.Value.Number(f64_from_u32(size)),writable:writable}} else {p});
    return Object{..value,properties:properties};
}
record Truncate { boundary:u32, blocked:Bool, }
fn truncate_boundary(size:u32,p:Property,state:Truncate)->Truncate {
    return array_index(p.key).fold(fn(i)=>if i>=size && !p.configurable && (!state.blocked || i>=state.boundary) {Truncate{boundary:i+1,blocked:true}} else {state},fn(unit)=>state);
}
fn array_length(objects:List<Object>,id:u64,value:Object,size:u32,writable:Bool)->Mutation {
    let old=array_size(value);
    if !array_writable(value) {return if size==old && !writable {Mutation{objects:objects,failure:None}} else {reject(objects,c.Failure.Type)};}
    let boundary=foldl(value.properties,Truncate{boundary:size,blocked:false},fn(p)=>fn(state)=>truncate_boundary(size,p,state));
    let properties=if size>=old {value.properties} else {
        foldl(value.properties,[],fn(p)=>fn(kept)=>if array_index(p.key).fold(fn(i)=>i>=boundary.boundary,fn(unit)=>false) {kept} else {kept.concat([p])})
    };
    let next=replace_length(Object{..value,properties:properties},if size>=old {size} else {boundary.boundary},writable);
    return Mutation{objects:replace(objects,id,next),failure:if size<old && boundary.blocked {Some(c.Failure.Type)} else {None}};
}
fn array_number(objects:List<Object>,id:u64,value:Object,assigned:v.Value,writable:Bool)->Mutation {
    return match assigned {
        v.Value.Number(n)=>if is_finite(n) && n>=0f64 && n<=4294967295f64 && trunc(n)==n {array_length(objects,id,value,number.uint32(n),writable)} else {reject(objects,c.Failure.Range)},
        v.Value.Undefined=>reject(objects,c.Failure.InvalidState),v.Value.Null=>reject(objects,c.Failure.InvalidState),v.Value.Boolean(b)=>reject(objects,c.Failure.InvalidState),
        v.Value.Text(s)=>reject(objects,c.Failure.InvalidState),v.Value.BigInteger(n)=>reject(objects,c.Failure.InvalidState),v.Value.Symbol(id)=>reject(objects,c.Failure.InvalidState),v.Value.Object(id)=>reject(objects,c.Failure.InvalidState),
    };
}
fn array_extend(update:Mutation,id:u64,index:Option<u32>)->Mutation {
    return if update.failure.fold(fn(error)=>true,fn(unit)=>false) {update} else {index.fold(fn(i)=>object(update.objects,id).fold(fn(value)=>
        if i>=array_size(value) {Mutation{objects:replace(update.objects,id,replace_length(value,i+1,array_writable(value))),failure:None}} else {update},fn(error)=>reject(update.objects,error)),fn(unit)=>update)};
}
fn array_write(objects:List<Object>,id:u64,value:Object,key:Key,assigned:v.Value)->Mutation {
    if named(key,[108,101,110,103,116,104]) {return if !array_writable(value) {reject(objects,c.Failure.Type)} else {array_number(objects,id,value,assigned,true)};}
    let index=array_index(key);
    return if index.fold(fn(i)=>i>=array_size(value) && !array_writable(value),fn(unit)=>false) {reject(objects,c.Failure.Type)} else {array_extend(write_own(objects,id,value,key,assigned),id,index)};
}
fn array_define(objects:List<Object>,id:u64,value:Object,item:Property)->Mutation {
    if named(item.key,[108,101,110,103,116,104]) {
        return if item.configurable || item.enumerable || item.accessor {reject(objects,c.Failure.Type)} else {array_number(objects,id,value,item.value,item.writable)};
    }
    let index=array_index(item.key);
    return if index.fold(fn(i)=>i>=array_size(value) && !array_writable(value),fn(unit)=>false) {reject(objects,c.Failure.Type)} else {array_extend(define_at(objects,id,value,item),id,index)};
}
fn erase(objects:List<Object>,id:u64,key:Key)->Mutation {
    return object(objects,id).fold(fn(object)=>erase_at(objects,id,object,key),fn(error)=>reject(objects,error));
}
fn erase_at(objects:List<Object>,id:u64,value:Object,key:Key)->Mutation {
    let item=own_object(value,key);
    let configurable=item.fold(fn(item)=>item.configurable,fn(unit)=>true);
    let slot=find(value.properties,key).slot;
    let properties=slot.fold(fn(index)=>value.properties.take(index).concat(value.properties.drop(index+1)),fn(unit)=>value.properties);
    return if configurable {Mutation{objects:replace(objects,id,Object{..value,properties:properties}),failure:None}} else {reject(objects,c.Failure.Type)};
}
fn prototype_for(value:v.Value)->u64 {
    return match value {v.Value.Boolean(b)=>7,v.Value.Number(n)=>8,v.Value.Text(s)=>9,v.Value.BigInteger(n)=>10,v.Value.Symbol(id)=>11,
        v.Value.Undefined=>0,v.Value.Null=>0,v.Value.Object(id)=>id};
}
fn descriptor(objects:List<Object>,value:v.Value,key:Key)->Result<Option<Property>,c.Failure> {
    if v.kind(value)<=1 {return Err(c.Failure.Type);}
    return match value {
        v.Value.Text(s)=>string_own(s,key).fold(fn(item)=>Ok(Some(item)),fn(unit)=>lookup(objects,9,key)),
        v.Value.Boolean(b)=>lookup(objects,7,key),v.Value.Number(n)=>lookup(objects,8,key),v.Value.BigInteger(n)=>lookup(objects,10,key),v.Value.Symbol(id)=>lookup(objects,11,key),
        v.Value.Object(id)=>lookup(objects,id,key),v.Value.Undefined=>Err(c.Failure.Type),v.Value.Null=>Err(c.Failure.Type),
    };
}
fn primitive_key(value:v.Value)->Result<Key,c.Failure> {
    return match value {
        v.Value.Symbol(id)=>Ok(Key.Symbol(id)),v.Value.Text(s)=>Ok(Key.Text(s)),
        v.Value.Undefined=>Err(c.Failure.InvalidState),v.Value.Null=>Err(c.Failure.InvalidState),v.Value.Boolean(b)=>Err(c.Failure.InvalidState),
        v.Value.Number(n)=>Err(c.Failure.InvalidState),v.Value.BigInteger(n)=>Err(c.Failure.InvalidState),v.Value.Object(id)=>Err(c.Failure.InvalidState),
    };
}
fn own_value(objects:List<Object>,value:v.Value,key:Key)->Result<Option<Property>,c.Failure> {
    return match value {
        v.Value.Object(id)=>own_at(objects,id,key),v.Value.Text(s)=>Ok(string_own(s,key)),v.Value.Boolean(b)=>Ok(None),
        v.Value.Number(n)=>Ok(None),v.Value.BigInteger(n)=>Ok(None),v.Value.Symbol(id)=>Ok(None),v.Value.Null=>Err(c.Failure.Type),v.Value.Undefined=>Err(c.Failure.Type),
    };
}
record PrototypeSearch { current:Option<u64>, found:Bool, failure:Option<c.Failure>, }
fn prototype_step(objects:List<Object>,wanted:u64,state:PrototypeSearch)->PrototypeSearch {
    return state.current.fold(fn(id)=>object(objects,id).fold(fn(value)=>PrototypeSearch{current:value.prototype,found:id==wanted,failure:None},
        fn(error)=>PrototypeSearch{current:None,found:false,failure:Some(error)}),fn(unit)=>state);
}
fn is_prototype(objects:List<Object>,wanted:u64,value:u64)->Result<Bool,c.Failure> {
    return object(objects,value).fold(fn(value)=>prototype_search(objects,wanted,value.prototype),fn(error)=>Err(error));
}
fn prototype_search(objects:List<Object>,wanted:u64,parent:Option<u64>)->Result<Bool,c.Failure> {
    let state=repeat_until(length(objects),PrototypeSearch{current:parent,found:false,failure:None},
        fn(state)=>state.found || !state.current.fold(fn(id)=>true,fn(unit)=>false) || state.failure.fold(fn(error)=>true,fn(unit)=>false),
        fn(index)=>fn(state)=>prototype_step(objects,wanted,state));
    return state.failure.fold(fn(error)=>Err(error),fn(unit)=>
        if !state.found && state.current.fold(fn(id)=>true,fn(unit)=>false) {Err(c.Failure.InvalidState)} else {Ok(state.found)});
}
fn literal_prototype(objects:List<Object>,id:u64,prototype:v.Value)->Mutation {
    return match prototype {
        v.Value.Object(parent)=>object(objects,id).fold(fn(value)=>Mutation{objects:replace(objects,id,Object{..value,prototype:Some(parent)}),failure:None},fn(error)=>reject(objects,error)),
        v.Value.Null=>object(objects,id).fold(fn(value)=>Mutation{objects:replace(objects,id,Object{..value,prototype:None}),failure:None},fn(error)=>reject(objects,error)),
        v.Value.Undefined=>Mutation{objects:objects,failure:None},v.Value.Boolean(b)=>Mutation{objects:objects,failure:None},
        v.Value.Number(n)=>Mutation{objects:objects,failure:None},v.Value.BigInteger(n)=>Mutation{objects:objects,failure:None},
        v.Value.Text(s)=>Mutation{objects:objects,failure:None},v.Value.Symbol(id)=>Mutation{objects:objects,failure:None},
    };
}
