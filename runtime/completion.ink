module Ink.Web.Completion;
import "value.ink" as v;

// Internal abstract-operation failures. JS error kinds must be materialised as
// ordinary heap objects before source handlers observe them. Capability and
// InvalidState are engine failures, never catchable JavaScript exceptions.
enum Failure { Reference, Type, Range, Syntax, Capability, InvalidState, }
enum Completion {
    Normal(v.Value), Return(v.Value), Throw(v.Value),
    Break(Option<u32>), Continue(Option<u32>),
}
record Evaluation { value:v.Value, failure:Option<Failure>, }
fn value(value:v.Value)->Evaluation {
    return Evaluation{value:value,failure:None};
}
fn failure(kind:Failure)->Evaluation {
    return Evaluation{value:v.Value.Undefined,failure:Some(kind)};
}
