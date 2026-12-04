module Ink.Web.IntrinsicProfile;
import "heap.ink" as h;
import "value.ink" as v;
import "text.ink" as text;

// The standard initial profile retains AddRestrictedFunctionProperties. The
// web strict profile models the distinct caller/arguments accessors observed
// in Node and JavaScriptCore for strict functions. Sloppy introspection is open.
enum Profile { EcmaInitial, WebStrict, }
fn accessor_function(objects:List<h.Object>,name:List<u32>,arity:u32)->h.Allocated {
    let id=word_widen_u32_to_u64(length(objects));
    return h.allocate(objects,h.Object{..h.empty(),prototype:Some(1),call:Some(h.Closure{
        function:4294967224,environment:0,lexical_this:None,lexical_new_target:None,
        class_constructor:false,derived_constructor:false,object:id,home:None}),properties:[
            h.property(text.code_units("length"),v.Value.Number(f64_from_u32(arity)),false,false,true),
            h.property(text.code_units("name"),v.Value.Text(name),false,false,true)]});
}
fn web_accessor(objects:List<h.Object>,name:List<u32>)->List<h.Object> {
    let getter=accessor_function(objects,text.code_units("get ").concat(name),0);
    let setter=accessor_function(getter.objects,text.code_units("set ").concat(name),1);
    return h.define(setter.objects,1,h.Property{..h.accessor(h.Key.Text(name),v.Value.Object(getter.id),v.Value.Object(setter.id)),enumerable:false}).objects;
}
fn apply(objects:List<h.Object>,profile:Profile)->List<h.Object> {
    return match profile {
        Profile.EcmaInitial=>objects,
        Profile.WebStrict=>web_accessor(web_accessor(objects,text.code_units("caller")),text.code_units("arguments")),
    };
}
