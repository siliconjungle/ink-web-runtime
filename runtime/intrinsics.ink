module Ink.Web.Intrinsics;
import "heap.ink" as h;
import "value.ink" as v;
import "text.ink" as text;
import "symbol.ink" as symbols;
import "iterator.ink" as iterators;
import "arguments.ink" as arguments;
import "intrinsic-profile.ink" as profiles;
import "collection.ink" as collections;
import "weak-collection.ink" as weak_collections;

record Realm { objects:List<h.Object>, object:u64, reflect:u64, symbol:u64, iterators:iterators.Prototypes, arguments:arguments.Intrinsics, collections:collections.Intrinsics, weak_collections:weak_collections.Intrinsics, }
record IteratorRealm { objects:List<h.Object>, prototypes:iterators.Prototypes, }
record SymbolConstants { objects:List<h.Object>, index:u32, }
record Method { name:String, arity:u32, code:u32, }
fn methods(objects:List<h.Object>,owner:u64,items:List<Method>)->List<h.Object> {
    return foldl(items,objects,fn(item)=>fn(objects)=>h.native(objects,owner,text.code_units(item.name),item.arity,item.code));
}
fn pending(objects:List<h.Object>,owner:u64,names:List<String>)->List<h.Object> {
    return foldl(names,objects,fn(name)=>fn(objects)=>h.define(objects,owner,h.Property{..h.property(text.code_units(name),v.Value.Undefined,true,false,true),reserved:true}).objects);
}
fn initial()->Realm {
    return for_profile(profiles.Profile.EcmaInitial);
}
fn for_profile(profile:profiles.Profile)->Realm {
    let constructor=h.function(h.initial(),4294967283,0,[79,98,106,101,99,116],1,false,false,0,v.Value.Undefined);
    let with_prototype=h.define(constructor.objects,constructor.id,h.property([112,114,111,116,111,116,121,112,101],v.Value.Object(0),false,false,false));
    let backlink=h.define(with_prototype.objects,0,h.property([99,111,110,115,116,114,117,99,116,111,114],v.Value.Object(constructor.id),true,false,true));
    let objects=methods(backlink.objects,constructor.id,[
        Method{name:"defineProperty",arity:3,code:4294967282},Method{name:"getOwnPropertyDescriptor",arity:2,code:4294967281},
        Method{name:"getOwnPropertyNames",arity:1,code:4294967280},Method{name:"getOwnPropertySymbols",arity:1,code:4294967279},
        Method{name:"keys",arity:1,code:4294967278},Method{name:"getPrototypeOf",arity:1,code:4294967277},
        Method{name:"setPrototypeOf",arity:2,code:4294967276},Method{name:"isExtensible",arity:1,code:4294967275},
        Method{name:"preventExtensions",arity:1,code:4294967274},Method{name:"create",arity:2,code:4294967273},
        Method{name:"is",arity:2,code:4294967272},Method{name:"hasOwn",arity:2,code:4294967271}]);
    let objects=methods(objects,constructor.id,[
        Method{name:"defineProperties",arity:2,code:4294967259},Method{name:"values",arity:1,code:4294967258},
        Method{name:"entries",arity:1,code:4294967257},Method{name:"assign",arity:2,code:4294967256},
        Method{name:"freeze",arity:1,code:4294967255},Method{name:"seal",arity:1,code:4294967254},
        Method{name:"isFrozen",arity:1,code:4294967253},Method{name:"isSealed",arity:1,code:4294967252},
        Method{name:"getOwnPropertyDescriptors",arity:1,code:4294967251}]);
    let objects=pending(objects,constructor.id,["fromEntries","groupBy"]);
    let objects=legacy_prototype(objects);
    let objects=methods(objects,0,[
        Method{name:"toLocaleString",arity:0,code:4294967248},
        Method{name:"__defineGetter__",arity:2,code:4294967247},Method{name:"__defineSetter__",arity:2,code:4294967246},
        Method{name:"__lookupGetter__",arity:1,code:4294967245},Method{name:"__lookupSetter__",arity:1,code:4294967244}]);
    let objects=methods(objects,1,[Method{name:"apply",arity:2,code:4294967241},Method{name:"bind",arity:1,code:4294967240}]);
    let reflect=h.allocate(objects,h.Object{..h.empty(),prototype:Some(0),properties:[h.data(h.Key.Symbol(1),v.Value.Text([82,101,102,108,101,99,116]),false,false,true)]});
    let objects=methods(reflect.objects,reflect.id,[
        Method{name:"defineProperty",arity:3,code:4294967270},Method{name:"getOwnPropertyDescriptor",arity:2,code:4294967269},
        Method{name:"ownKeys",arity:1,code:4294967268},Method{name:"getPrototypeOf",arity:1,code:4294967267},
        Method{name:"setPrototypeOf",arity:2,code:4294967266},Method{name:"isExtensible",arity:1,code:4294967265},
        Method{name:"preventExtensions",arity:1,code:4294967264},Method{name:"has",arity:2,code:4294967263},
        Method{name:"get",arity:2,code:4294967262},Method{name:"set",arity:3,code:4294967261},
        Method{name:"deleteProperty",arity:2,code:4294967260},
        Method{name:"apply",arity:3,code:4294967243},Method{name:"construct",arity:2,code:4294967242}]);
    let symbol=symbol_constructor(objects);
    let iterator=iterator_realm(symbol.objects);
    let values=h.get(iterator.objects,12,text.code_units("values")).fold(fn(value)=>h.identity(value).fold(fn(id)=>id,fn(unit)=>0),fn(error)=>0);
    let restricted=arguments.realm(iterator.objects,values);
    let collection=collections.realm(profiles.apply(restricted.objects,profile),iterator.prototypes.iterator);
    let has_instance=collections.function(collection.objects,text.code_units("[Symbol.hasInstance]"),1,4294967196);
    let objects=h.define(has_instance.objects,1,h.data(h.Key.Symbol(2),v.Value.Object(has_instance.id),false,false,false)).objects;
    let weak=weak_collections.realm(objects);
    return Realm{objects:weak.objects,object:constructor.id,reflect:reflect.id,symbol:symbol.id,iterators:iterator.prototypes,arguments:restricted.intrinsics,collections:collection.intrinsics,weak_collections:weak.intrinsics};
}
fn iterator_realm(objects:List<h.Object>)->IteratorRealm {
    let shared=h.literal(objects);
    let identity=h.function(shared.objects,4294967227,0,text.code_units("[Symbol.iterator]"),0,false,false,0,v.Value.Undefined);
    let objects=h.define(identity.objects,shared.id,h.data(h.Key.Symbol(3),v.Value.Object(identity.id),true,false,true)).objects;
    let objects=pending(objects,shared.id,["constructor","drop","every","filter","find","flatMap","forEach","map","reduce","some","take","toArray"]);
    let objects=h.define(objects,shared.id,h.Property{..h.data(h.Key.Symbol(1),v.Value.Undefined,false,false,true),reserved:true}).objects;
    let array=h.allocate(objects,h.Object{..h.empty(),prototype:Some(shared.id),properties:[h.data(h.Key.Symbol(1),v.Value.Text(text.code_units("Array Iterator")),false,false,true)]});
    let objects=methods(array.objects,array.id,[Method{name:"next",arity:0,code:4294967228}]);
    let string=h.allocate(objects,h.Object{..h.empty(),prototype:Some(shared.id),properties:[h.data(h.Key.Symbol(1),v.Value.Text(text.code_units("String Iterator")),false,false,true)]});
    let objects=methods(string.objects,string.id,[Method{name:"next",arity:0,code:4294967226}]);
    let objects=methods(objects,12,[Method{name:"values",arity:0,code:4294967231},Method{name:"keys",arity:0,code:4294967230},Method{name:"entries",arity:0,code:4294967229}]);
    let values=h.get(objects,12,text.code_units("values"));
    let objects=h.define(objects,12,h.data(h.Key.Symbol(3),values.fold(fn(value)=>value,fn(error)=>v.Value.Undefined),true,false,true)).objects;
    let characters=h.function(objects,4294967225,0,text.code_units("[Symbol.iterator]"),0,false,false,0,v.Value.Undefined);
    let objects=h.define(characters.objects,9,h.data(h.Key.Symbol(3),v.Value.Object(characters.id),true,false,true)).objects;
    return IteratorRealm{objects:objects,prototypes:iterators.Prototypes{iterator:shared.id,array:array.id,string:string.id}};
}
fn symbol_constructor(objects:List<h.Object>)->h.Allocated {
    let constructor=h.function(objects,4294967238,0,text.code_units("Symbol"),0,false,false,0,v.Value.Undefined);
    let objects=h.define(constructor.objects,constructor.id,h.property(text.code_units("prototype"),v.Value.Object(11),false,false,false)).objects;
    let objects=methods(objects,constructor.id,[Method{name:"for",arity:1,code:4294967237},Method{name:"keyFor",arity:1,code:4294967236}]);
    let constants=foldl(symbols.known(),SymbolConstants{objects:objects,index:0},fn(name)=>fn(state)=>
        SymbolConstants{objects:h.define(state.objects,constructor.id,h.property(text.code_units(name),v.Value.Symbol(word_widen_u32_to_u64(state.index)),false,false,false)).objects,index:state.index+1});
    return h.Allocated{objects:symbol_prototype(constants.objects,constructor.id),id:constructor.id};
}
fn symbol_prototype(objects:List<h.Object>,constructor:u64)->List<h.Object> {
    let objects=h.define(objects,11,h.property(text.code_units("constructor"),v.Value.Object(constructor),true,false,true)).objects;
    let objects=methods(objects,11,[Method{name:"toString",arity:0,code:4294967235},Method{name:"valueOf",arity:0,code:4294967234}]);
    let getter=h.function(objects,4294967233,0,text.code_units("get description"),0,false,false,0,v.Value.Undefined);
    let objects=h.define(getter.objects,11,h.Property{..h.accessor(h.Key.Text(text.code_units("description")),v.Value.Object(getter.id),v.Value.Undefined),enumerable:false}).objects;
    let primitive=h.function(objects,4294967232,0,text.code_units("[Symbol.toPrimitive]"),1,false,false,0,v.Value.Undefined);
    let objects=h.define(primitive.objects,11,h.data(h.Key.Symbol(0),v.Value.Object(primitive.id),false,false,true)).objects;
    return h.define(objects,11,h.data(h.Key.Symbol(1),v.Value.Text(text.code_units("Symbol")),false,false,true)).objects;
}
fn legacy_prototype(objects:List<h.Object>)->List<h.Object> {
    let getter=h.function(objects,4294967250,0,text.code_units("get __proto__"),0,false,false,0,v.Value.Undefined);
    let setter=h.function(getter.objects,4294967249,0,text.code_units("set __proto__"),1,false,false,0,v.Value.Undefined);
    return h.define(setter.objects,0,h.Property{..h.accessor(h.Key.Text(text.code_units("__proto__")),v.Value.Object(getter.id),v.Value.Object(setter.id)),enumerable:false}).objects;
}
