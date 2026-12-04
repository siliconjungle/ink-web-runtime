module Ink.Web.DOMError;
import "dom-tree.ink" as tree;

enum Error { Tree(tree.Failure), Type, IndexSize, InvalidCharacter, Namespace, }
fn mutation(value:Result<tree.Mutation,tree.Failure>)->Result<tree.Mutation,Error> {
    return value.fold(fn(value)=>Ok(value),fn(error)=>Err(Error.Tree(error)));
}
