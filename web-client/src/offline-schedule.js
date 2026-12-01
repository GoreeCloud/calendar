import {parseDate,dateKey} from './dav.js';
import {maxSnapshotBytes} from './encrypted-snapshot.js';
export const maxOfflineFileBytes=maxSnapshotBytes+53;
const stamp=(date,allDay)=>allDay?dateKey(date).replaceAll('-',''):date.toISOString().replace(/[-:]/g,'').replace(/\.\d+Z$/,'Z');
export function offlineEntry(event,calendar){
 if(!event.start||!event.end||event.end<=event.start)return null;
 return {title:event.title,calendar,start:stamp(event.start,event.allDay),end:stamp(event.end,event.allDay),allDay:event.allDay};
}
export function decodeOffline(bytes){
 try{
  if(!(bytes instanceof Uint8Array)||!bytes.length||bytes.length>maxSnapshotBytes)throw Error();
  const root=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes));
  if(!root||Object.keys(root).sort().join(',')!=='captured,entries,version'||root.version!==1||typeof root.captured!=='string'||!root.captured.endsWith('Z')||!Number.isFinite(Date.parse(root.captured))||!Array.isArray(root.entries)||root.entries.length>5000)throw Error();
  for(const e of root.entries){
   if(!e||Object.keys(e).sort().join(',')!=='allDay,calendar,end,start,title'||typeof e.title!=='string'||e.title.length>2048||typeof e.calendar!=='string'||e.calendar.length>512||typeof e.start!=='string'||typeof e.end!=='string'||typeof e.allDay!=='boolean')throw Error();
   const a=parseDate(e.start),b=parseDate(e.end);
   if(!a||!b||b<=a||e.allDay!==(e.start.length===8)||e.allDay!==(e.end.length===8))throw Error();
  }
  return {...root,entries:root.entries.sort((a,b)=>parseDate(a.start)-parseDate(b.start))};
 }catch{throw Error('Invalid offline schedule format.');}
}
export function encodeOffline(entries,captured){
 const bytes=new TextEncoder().encode(JSON.stringify({version:1,captured:captured.toISOString(),entries}));
 decodeOffline(bytes);return bytes;
}
