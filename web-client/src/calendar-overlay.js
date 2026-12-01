export function ownsResource(calendar,resource){
 try{
  const c=new URL(calendar,globalThis.location?.origin??'https://fixture.invalid'),r=new URL(resource,globalThis.location?.origin??'https://fixture.invalid');
  if(c.origin!==r.origin||r.search||r.hash||r.username||r.password)return false;
  const base=c.pathname.endsWith('/')?c.pathname:c.pathname+'/';
  if(!r.pathname.startsWith(base))return false;
  const tail=decodeURIComponent(r.pathname.slice(base.length));
  return !!tail&&!/[/%\\]/.test(tail)&&tail!=='.'&&tail!=='..'&&tail.endsWith('.ics');
 }catch{return false;}
}
export function ownerOf(calendars,event){const found=calendars.filter(c=>ownsResource(c.uri,event.uri));return found.length===1?found[0]:null;}
export async function loadVisible(calendars,visible,load){
 const selected=calendars.filter(c=>visible.includes(c.uri)),out=[],seen=new Set();
 for(let i=0;i<selected.length;i+=3){const group=selected.slice(i,i+3),lists=await Promise.all(group.map(load));for(let j=0;j<group.length;j++)for(const e of lists[j]){
  if(!ownsResource(group[j].uri,e.uri)||seen.has(e.uri))throw Error('Unsafe or duplicate calendar resource returned.');seen.add(e.uri);out.push(e);
 }}
 return out.sort((a,b)=>(a.start??new Date(8640000000000000))-(b.start??new Date(8640000000000000)));
}
export const calendarToneNames=['Lagoon','Green','Amber','Neutral'];
export function collectionTone(calendars,c,overrides=new Map()){
 const tone=overrides.get(c.uri);
 return Number.isInteger(tone)&&tone>=0&&tone<calendarToneNames.length?tone:Math.max(0,calendars.indexOf(c))%calendarToneNames.length;
}
export function calendarTone(calendars,event,overrides=new Map()){
 const c=ownerOf(calendars,event);return c?collectionTone(calendars,c,overrides):0;
}
