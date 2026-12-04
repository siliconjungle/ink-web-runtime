module Ink.Web.IterationRecord;
import "value.ink" as v;

// A consumer record is distinct from an iterator's own native cursor. It is
// private to the consuming pattern, and remains ordinary resumable heap data.
record Record { iterator:v.Value, next:v.Value, done:Bool, }
fn create(iterator:v.Value,next:v.Value)->Record {return Record{iterator:iterator,next:next,done:false};}
fn completed(record:Record,done:Bool)->Record {return Record{..record,done:done};}
