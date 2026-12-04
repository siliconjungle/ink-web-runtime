module Ink.Web.Enumeration;

// Private For-In state. Neither the cursor nor its protocol is exposed to
// source programs. Each descriptor/prototype transition is resumable work.
record Cursor { current:Option<u64>, loaded:Bool, keys:List<List<u32>>, index:u32, visited:List<List<u32>>, }
fn start(current:Option<u64>)->Cursor {return Cursor{current:current,loaded:false,keys:[],index:0,visited:[]};}
fn snapshot(cursor:Cursor,keys:List<List<u32>>)->Cursor {return Cursor{..cursor,loaded:true,keys:keys,index:0};}
fn advance(cursor:Cursor)->Cursor {return Cursor{..cursor,index:cursor.index+1};}
fn seen(cursor:Cursor,key:List<u32>)->Bool {return foldl(cursor.visited,false,fn(item)=>fn(found)=>found || item==key);}
fn visit(cursor:Cursor,key:List<u32>)->Cursor {return Cursor{..cursor,visited:cursor.visited.concat([key])};}
fn parent(cursor:Cursor,current:Option<u64>)->Cursor {return Cursor{..cursor,current:current,loaded:false,keys:[],index:0};}
