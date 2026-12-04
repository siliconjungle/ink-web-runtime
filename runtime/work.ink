module Ink.Web.Work;
import "value.ink" as v;
import "environment.ink" as e;
import "integer-text.ink" as integer_text;
import "descriptor.ink" as d;
import "aggregate.ink" as aggregate;
import "call-list.ink" as call_list;
import "grouping.ink" as grouping;
import "set-operation.ink" as set_operation;

// Property references retain the raw key Value: GetValue and PutValue each
// perform their specified ToPropertyKey work, including observable callbacks.
record PropertyReference { base:v.Value, key:v.Value, }
record SuperReference { base:v.Value, receiver:v.Value, key:v.Value, }
enum Reference { Binding(e.Reference), Unresolvable(u32), Property(PropertyReference), Super(SuperReference), }
// Internal work is resumable ordinary data. Calls save the caller's work list
// and clear it for the callee, so no parent operation runs inside a callback.
record Job { operation:u32, a:u32, b:u32, left:v.Value, right:v.Value, third:v.Value, reference:Reference, arguments:List<v.Value>, formatting:Option<integer_text.State>, descriptor:d.Descriptor, aggregate:Option<aggregate.State>, call_list:Option<call_list.State>, grouping:Option<grouping.Data>, set_operation:Option<set_operation.State>, }
fn job(operation:u32,left:v.Value,right:v.Value,a:u32,b:u32)->Job {
    return Job{operation:operation,a:a,b:b,left:left,right:right,third:v.Value.Undefined,reference:Reference.Unresolvable(0),arguments:[],formatting:None,descriptor:d.empty(),aggregate:None,call_list:None,grouping:None,set_operation:None};
}
