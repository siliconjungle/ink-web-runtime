module Ink.Web.Control;
import "value.ink" as v;
import "completion.ink" as c;
import "number.ink" as number;

// A synchronous shared finalizer resumes at a checked instruction boundary.
// Its private continuation cell belongs to the current function environment;
// recursive function activations therefore do not overwrite one another.
fn continuation(pc:u32)->v.Value {return v.Value.Number(f64_from_u32(pc));}
fn number_pc(value:f64,size:u32)->Result<u32,c.Failure> {
    let index=number.uint32(value);
    return if value==f64_from_u32(index) && index<size {Ok(index)} else {Err(c.Failure.InvalidState)};
}
fn resume(value:v.Value,size:u32)->Result<u32,c.Failure> {
    return match value {
        v.Value.Number(n)=>number_pc(n,size),
        v.Value.Undefined=>Err(c.Failure.InvalidState),v.Value.Null=>Err(c.Failure.InvalidState),
        v.Value.Boolean(b)=>Err(c.Failure.InvalidState),v.Value.BigInteger(n)=>Err(c.Failure.InvalidState),
        v.Value.Text(s)=>Err(c.Failure.InvalidState),v.Value.Symbol(id)=>Err(c.Failure.InvalidState),
        v.Value.Object(id)=>Err(c.Failure.InvalidState),
    };
}
