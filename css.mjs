import * as kernel from './generated/css-syntax.mjs';
import artifact from './generated/css-syntax.json' with {type:'json'};

// Optional host bridge to an existing generic lowering of the ordinary Ink
// libraries. Root runtime-path imports do not load this generated kernel.
export const cssSyntaxIdentity=Object.freeze({format:artifact.format,source_revision:artifact.source_revision,compiler_sha256:artifact.compiler_sha256,core_sha256:artifact.core_sha256,entry_sha256:artifact.entry_sha256});
export class CSSSyntaxError extends Error {
  constructor(code,message){super(message);this.name='CSSSyntaxError';this.code=code;}
}
const maximum=8_000_000;
function legacy(profile){
  if(!['current','legacy-characters'].includes(profile))throw new CSSSyntaxError('css-configuration','Expected current or legacy-characters CSS token profile');
  return profile==='legacy-characters';
}
function units(source){
  if(typeof source!=='string')throw new CSSSyntaxError('css-component-input','CSS input must be source text');
  if(source.length>maximum)throw new CSSSyntaxError('source-budget','CSS source exceeds16MB of UTF16 units');
  return Array.from({length:source.length},(_,index)=>source.charCodeAt(index));
}
function text(value){let output='';for(let i=0;i<value.length;i+=4096)output+=String.fromCharCode(...value.slice(i,i+4096));return output;}
function failure(code){
  if(code===3)throw new CSSSyntaxError('css-budget','CSS syntax resource budget exceeded');
  if(code===4)throw new CSSSyntaxError('css-unrepresentable','Token fields cannot be represented by this CSS token stream');
  throw new CSSSyntaxError('css-component-input','Invalid CSS syntax input');
}
export function preprocessCSS(source){return text(kernel.call('css_preprocess',[units(source)]));}
export function captureCSS(source,{profile='current',maxTokens=65535}={}){
  const historical=legacy(profile);
  if(!Number.isInteger(maxTokens)||maxTokens<1||maxTokens>65535)throw new CSSSyntaxError('css-component-input','Expected a token budget from1 to65535');
  const result=kernel.call('css_capture',[units(source),historical,maxTokens]);
  if(!result.ok)failure(result.failure);
  return {tokens:result.tokens,preprocessed:text(result.preprocessed),errors:result.errors,profile};
}
function tokenInputs(tokens){
  if(!Array.isArray(tokens))throw new CSSSyntaxError('css-component-input','Expected CSS token records');
  if(tokens.length>65535)throw new CSSSyntaxError('css-budget','CSS token count exceeds65535');
  let semanticUnits=0,rawUnits=0;
  return tokens.map(token=>{
    if(!token||typeof token!=='object'||!Number.isInteger(token.kind)||token.kind<1||token.kind>24||!Number.isInteger(token.flags)||token.flags<0||token.flags>1)throw new CSSSyntaxError('css-component-input','Invalid CSS token kind or flag');
    for(const name of ['raw','value','number']){
      if(!Array.isArray(token[name]))throw new CSSSyntaxError('css-component-input','Expected UTF16 token fields');
      if(name==='raw')rawUnits+=token[name].length;else semanticUnits+=token[name].length;
      if(rawUnits>maximum||semanticUnits>maximum)throw new CSSSyntaxError('css-budget','CSS token field budget exceeded');
      for(const unit of token[name])if(!Number.isInteger(unit)||unit<0||unit>65535)throw new CSSSyntaxError('css-component-input','CSS token field contains a non-UTF16 unit');
    }
    return {kind:token.kind,raw:token.raw,value:token.value,number:token.number,flags:token.flags};
  });
}
export function serializeCSSTokens(tokens,{profile='current',maxOutputLength=maximum}={}){
  const historical=legacy(profile);
  if(!Number.isInteger(maxOutputLength)||maxOutputLength<1||maxOutputLength>maximum)throw new CSSSyntaxError('css-component-input','Expected an output budget from1 to8000000 UTF16 units');
  const result=kernel.call('css_serialize',[tokenInputs(tokens),historical,maxOutputLength]);
  if(!result.ok)failure(result.failure);
  return text(result.text);
}
