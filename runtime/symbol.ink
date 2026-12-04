module Ink.Web.Symbol;
import "value.ink" as v;
import "heap.ink" as h;
import "completion.ink" as c;
import "text.ink" as text;

record Entry { description:Option<List<u32>>, registry:Option<List<u32>>, }
record Store { entries:List<Entry>, }
record Allocated { store:Store, value:v.Value, }
record Search { index:u32, found:Option<u64>, }
// Existing VM well-known identities 0..4 are stable. Subsequent entries append
// the remaining ES2026 keys and the modern resource-management keys. Ordinary
// symbols start at 16; identity 15 remains reserved for a future protocol key.
fn known()->List<String> {
    return ["toPrimitive","toStringTag","hasInstance","iterator","unscopables",
        "asyncIterator","isConcatSpreadable","match","matchAll","replace","search","species","split","dispose","asyncDispose"];
}
fn empty()->Store {return Store{entries:[]};}
fn missing()->Entry {return Entry{description:None,registry:None};}
fn valid(store:Store,id:u64)->Bool {
    return id<word_widen_u32_to_u64(length(known())) || (id>=16 && id-16<word_widen_u32_to_u64(length(store.entries)));
}
fn entry(store:Store,id:u64)->Result<Entry,c.Failure> {
    if id<word_widen_u32_to_u64(length(known())) {
        return Ok(Entry{description:Some(text.code_units("Symbol.").concat(text.code_units(known().at_or(word_narrow_u64_to_u32(id),"")))),registry:None});
    }
    return if !valid(store,id) {Err(c.Failure.InvalidState)} else {Ok(store.entries.at_or(word_narrow_u64_to_u32(id-16),missing()))};
}
fn fresh(store:Store,description:Option<List<u32>>,registry:Option<List<u32>>)->Result<Allocated,c.Failure> {
    return if length(store.entries)==4294967295 {Err(c.Failure.Capability)} else {
        Ok(Allocated{store:Store{entries:store.entries.concat([Entry{description:description,registry:registry}])},value:v.Value.Symbol(16+word_widen_u32_to_u64(length(store.entries)))})
    };
}
fn registered(store:Store,key:List<u32>)->Option<u64> {
    let result=foldl(store.entries,Search{index:0,found:None},fn(item)=>fn(search)=>
        Search{index:search.index+1,found:if item.registry==Some(key) {Some(16+word_widen_u32_to_u64(search.index))} else {search.found}});
    return result.found;
}
fn intern(store:Store,key:List<u32>)->Result<Allocated,c.Failure> {
    return registered(store,key).fold(fn(id)=>Ok(Allocated{store:store,value:v.Value.Symbol(id)}),fn(unit)=>fresh(store,Some(key),Some(key)));
}
fn description(store:Store,id:u64)->Result<v.Value,c.Failure> {
    return entry(store,id).fold(fn(item)=>Ok(item.description.fold(fn(name)=>v.Value.Text(name),fn(unit)=>v.Value.Undefined)),fn(error)=>Err(error));
}
fn registry_key(store:Store,id:u64)->Result<v.Value,c.Failure> {
    return entry(store,id).fold(fn(item)=>Ok(item.registry.fold(fn(name)=>v.Value.Text(name),fn(unit)=>v.Value.Undefined)),fn(error)=>Err(error));
}
fn descriptive(store:Store,id:u64)->Result<List<u32>,c.Failure> {
    return entry(store,id).fold(fn(item)=>Ok(text.code_units("Symbol(").concat(item.description.fold(fn(name)=>name,fn(unit)=>[])).concat([41])),fn(error)=>Err(error));
}
fn function_name(store:Store,id:u64)->Result<List<u32>,c.Failure> {
    let prefix:List<u32>=[91];
    return entry(store,id).fold(fn(item)=>Ok(item.description.fold(fn(name)=>prefix.concat(name).concat([93]),fn(unit)=>[])),fn(error)=>Err(error));
}
fn this_value(objects:List<h.Object>,value:v.Value)->Result<u64,c.Failure> {
    return match value {
        v.Value.Symbol(id)=>Ok(id),
        v.Value.Object(id)=>h.object(objects,id).fold(fn(object)=>object.boxed.fold(fn(value)=>primitive(value),fn(unit)=>Err(c.Failure.Type)),fn(error)=>Err(error)),
        v.Value.Undefined=>Err(c.Failure.Type),v.Value.Null=>Err(c.Failure.Type),v.Value.Boolean(b)=>Err(c.Failure.Type),
        v.Value.Number(n)=>Err(c.Failure.Type),v.Value.BigInteger(n)=>Err(c.Failure.Type),v.Value.Text(s)=>Err(c.Failure.Type),
    };
}
fn primitive(value:v.Value)->Result<u64,c.Failure> {
    return match value {
        v.Value.Symbol(id)=>Ok(id),v.Value.Undefined=>Err(c.Failure.Type),v.Value.Null=>Err(c.Failure.Type),v.Value.Boolean(b)=>Err(c.Failure.Type),
        v.Value.Number(n)=>Err(c.Failure.Type),v.Value.BigInteger(n)=>Err(c.Failure.Type),v.Value.Text(s)=>Err(c.Failure.Type),v.Value.Object(id)=>Err(c.Failure.Type),
    };
}
