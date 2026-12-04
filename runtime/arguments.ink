module Ink.Web.Arguments;
import "heap.ink" as h;
import "value.ink" as v;
import "text.ink" as text;
import "word-text.ink" as word_text;

// Strict-module arguments are ordinary objects. The private brand corresponds
// to the presence of [[ParameterMap]], whose value is undefined (no aliasing).
record Intrinsics { thrower:u64, values:u64, }
record Realm { objects:List<h.Object>, intrinsics:Intrinsics, }
fn realm(objects:List<h.Object>,values:u64)->Realm {
    let allocated=h.function(objects,4294967224,0,[],0,false,false,0,v.Value.Undefined);
    let thrower=allocated.objects.at_or(word_narrow_u64_to_u32(allocated.id),h.empty());
    let properties=[h.property(text.code_units("length"),v.Value.Number(0f64),false,false,false),
        h.property(text.code_units("name"),v.Value.Text([]),false,false,false)];
    let objects=h.replace(allocated.objects,allocated.id,h.Object{..thrower,extensible:false,properties:properties});
    let restricted=h.Property{..h.accessor(h.Key.Text(text.code_units("callee")),v.Value.Object(allocated.id),v.Value.Object(allocated.id)),enumerable:false,configurable:false};
    let caller=h.Property{..restricted,key:h.Key.Text(text.code_units("caller")),configurable:true};
    let arguments=h.Property{..caller,key:h.Key.Text(text.code_units("arguments"))};
    let objects=h.define(objects,1,caller).objects;
    let objects=h.define(objects,1,arguments).objects;
    return Realm{objects:objects,intrinsics:Intrinsics{thrower:allocated.id,values:values}};
}
fn create(objects:List<h.Object>,size:u32)->h.Allocated {
    return h.allocate(objects,h.Object{..h.empty(),prototype:Some(0),arguments_object:true,properties:[
        h.property(text.code_units("length"),v.Value.Number(f64_from_u32(size)),true,false,true)]});
}
fn index(index:u32,value:v.Value)->h.Property {
    return h.property(word_text.render(word_widen_u32_to_u64(index)),value,true,true,true);
}
fn finish(intrinsics:Intrinsics)->List<h.Property> {
    return [h.data(h.Key.Symbol(3),v.Value.Object(intrinsics.values),true,false,true),
        h.Property{..h.accessor(h.Key.Text(text.code_units("callee")),v.Value.Object(intrinsics.thrower),v.Value.Object(intrinsics.thrower)),enumerable:false,configurable:false}];
}
