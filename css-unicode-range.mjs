import * as kernel from './generated/css-unicode.mjs';
import artifact from './generated/css-unicode.json' with {type:'json'};
export const cssUnicodeIdentity=Object.freeze({format:artifact.format,source_revision:artifact.source_revision,compiler_sha256:artifact.compiler_sha256,core_sha256:artifact.core_sha256,entry_sha256:artifact.entry_sha256});
export class CSSUnicodeError extends Error {constructor(code,message){super(message);this.name='CSSUnicodeError';this.code=code;}}
const maximum=8_000_000;
function integer(value,min,max){return Number.isInteger(value)&&value>=min&&value<=max;}
function fail(code){throw new CSSUnicodeError(code===3?'css-budget':code===2?'css-unicode-syntax':'css-unicode-input',code===3?'CSS unicode-range resource budget exceeded':code===2?'Invalid unicode-range font descriptor':'Invalid unicode-range input');}
function text(units){let value='';for(let i=0;i<units.length;i+=4096)value+=String.fromCharCode(...units.slice(i,i+4096));return value;}
export function captureUnicodeRanges(source,{maxRanges=65535}={}){
  if(typeof source!=='string'||!integer(maxRanges,1,65535))fail(1);
  if(source.length>maximum)fail(3);
  const input=Array.from({length:source.length},(_,i)=>source.charCodeAt(i)),result=kernel.call('css_unicode_capture',[input,maxRanges]);
  if(!result.ok)fail(result.failure);
  return {ranges:result.ranges,spans:result.spans,normalized:text(result.normalized)};
}
export function serializeUnicodeRanges(ranges,{maxOutput=maximum}={}){
  if(!Array.isArray(ranges)||!integer(maxOutput,1,maximum))fail(1);
  if(ranges.length>65535)fail(3);
  const input=ranges.map(range=>{if(!range||!integer(range.first,0,4294967295)||!integer(range.last,0,4294967295))fail(1);return {first:range.first,last:range.last};});
  const result=kernel.call('css_unicode_serialize',[input,maxOutput]);if(!result.ok)fail(result.failure);return text(result.text);
}
