module Ink.Web.Array;
import "value.ink" as v;
import "heap.ink" as h;
import "completion.ink" as c;
import "operations.ink" as operations;
import "text.ink" as text;
import "word-text.ink" as word_text;

// Pure helpers for the resumable array operations in Machine. Sparse storage
// remains the ordinary property heap; no vector allocation follows JS length.
fn number(value:v.Value)->f64 {return match value {
    v.Value.Number(n)=>n,v.Value.Undefined=>0f64,v.Value.Null=>0f64,v.Value.Boolean(b)=>0f64,v.Value.BigInteger(n)=>0f64,
    v.Value.Text(s)=>0f64,v.Value.Symbol(id)=>0f64,v.Value.Object(id)=>0f64,
};}
fn to_length(value:v.Value)->c.Evaluation {
    let converted=operations.to_number(value);
    let n=number(converted.value);
    return converted.failure.fold(fn(error)=>converted,fn(unit)=>c.value(v.Value.Number(
        if is_nan(n) || n<=0f64 {0f64} else {if n>=9007199254740991f64 {9007199254740991f64} else {trunc(n)}})));
}
fn key(index:f64)->h.Key {
    // LengthOfArrayLike and the method cursors produce nonnegative safe
    // integers. Check that domain at runtime; do not infer it from TS types.
    return if index>=0f64 && index<=9007199254740991f64 && trunc(index)==index {
        u64_from_f64(index).fold(fn(word)=>h.Key.Text(word_text.render(word)),fn(unit)=>h.Key.Text(text.from_number(index)))
    } else {h.Key.Text(text.from_number(index))};
}
fn length_key()->h.Key {return h.Key.Text([108,101,110,103,116,104]);}
