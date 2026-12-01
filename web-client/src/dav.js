const DAV='DAV:', CAL='urn:ietf:params:xml:ns:caldav';
const all=(n,ns,name)=>Array.from(n.getElementsByTagNameNS(ns,name));
const first=(n,ns,name)=>all(n,ns,name)[0];
const responses=n=>all(n,DAV,'response');
const props=r=>all(r,DAV,'propstat').filter(p=>/\s200(?:\s|$)/.test(first(p,DAV,'status')?.textContent??'')).map(p=>first(p,DAV,'prop')).filter(Boolean);
const val=(r,ns,name,nested=false)=>{for(const p of props(r)){const e=first(p,ns,name);if(e)return nested?first(e,DAV,'href')?.textContent:e.textContent;}};
export function davHref(from,value,origin){
  const u=new URL(value,from);
  if(u.origin!==origin||u.username||u.password||u.search||u.hash)throw Error('Unsafe calendar URL.');
  if(!u.pathname.startsWith('/dav/')){
    if(!value.startsWith('/')||value.startsWith('//'))throw Error('Unexpected calendar path.');
    return new URL('/dav'+value,origin).href;
  }
  return u.href;
}
export const unescapeText=s=>s.replace(/\\([nN,;\\])/g,(_,c)=>c.toLowerCase()==='n'?'\n':c);
export const escapeText=s=>s.replaceAll('\\','\\\\').replace(/\r\n|\r|\n/g,'\\n').replaceAll(';','\\;').replaceAll(',','\\,');
export function parseDate(v){
  const m=/^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})Z)?$/.exec(v??'');
  if(!m)return null;
  const [,y,mo,d,h,mi,s]=m.map(Number);
  if(y<1||mo<1||mo>12||d<1||h>23||mi>59||s>59)return null;
  const check=new Date(0);check.setUTCFullYear(y,mo-1,d);check.setUTCHours(h||0,mi||0,s||0,0);
  if(check.getUTCFullYear()!==y||check.getUTCMonth()!==mo-1||check.getUTCDate()!==d)return null;
  if(Number.isNaN(h)){const local=new Date(0);local.setFullYear(y,mo-1,d);local.setHours(0,0,0,0);return local;}
  return check;
}
export function declaredAttendees(body){
 const result=new Set();let depth=0;
 for(const line of body){
  if(line.startsWith('BEGIN:')){depth++;continue;}if(line.startsWith('END:')){depth--;continue;}
  if(depth!==0||!/^ATTENDEE[:;]/i.test(line))continue;
  let quoted=false,separator=-1;
  for(let i=0;i<line.length;i++){if(line[i]==='"')quoted=!quoted;if(line[i]===':'&&!quoted){separator=i;break;}}
  if(separator<0)continue;
  const value=line.slice(separator+1);if(!value.toLowerCase().startsWith('mailto:'))continue;
  const address=value.slice(7);
  if(address.length<=254&&/^[^\s<>?&#%:@]+@[^\s<>?&#%:@]+$/.test(address)){result.add(address);if(result.size>=32)break;}
 }
 return [...result];
}
export function simpleReminder(body){
 const a=body.indexOf('BEGIN:VALARM'),b=body.indexOf('END:VALARM');
 if(a<0||b<=a||body.filter(l=>l==='BEGIN:VALARM').length!==1||body.filter(l=>l==='END:VALARM').length!==1)return null;
 const fields=body.slice(a+1,b),triggers=fields.filter(l=>/^TRIGGER:-PT(5|10|15|30|60)M$/.test(l));
 return fields.length===3&&fields.filter(l=>l==='ACTION:DISPLAY').length===1&&fields.filter(l=>l.startsWith('DESCRIPTION:')).length===1&&triggers.length===1?Number(triggers[0].slice(11,-1)):null;
}
export function parseEvent(uri,etag,raw){
  const lines=raw.replace(/\r?\n[ \t]/g,'').split(/\r?\n/).filter(Boolean);
  const i=lines.indexOf('BEGIN:VEVENT'),j=lines.indexOf('END:VEVENT',i);
  const body=i>=0&&j>i?lines.slice(i+1,j):[];
  const top=[];let depth=0;for(const line of body){if(line.startsWith('BEGIN:')){depth++;continue;}if(line.startsWith('END:')){depth--;continue;}if(depth===0)top.push(line);}const field=name=>{const l=top.find(x=>x.split(':')[0].split(';')[0].toUpperCase()===name);return l?.slice(l.indexOf(':')+1);};
  const start=parseDate(field('DTSTART')),end=parseDate(field('DTEND'));
  const allDay=/^\d{8}$/.test(field('DTSTART')??'');
  const allowed=new Set(['UID','DTSTAMP','DTSTART','DTEND','SUMMARY','DESCRIPTION','LOCATION','SEQUENCE']);
  const outside=lines.slice(0,i).concat(lines.slice(j+1));
  const keys=body.map(l=>l.split(':')[0].split(';')[0]);
  const editable=typeof etag==='string'&&/^"[^"]+"$/.test(etag)&&!!start&&!!end&&end>start&&allDay===/^\d{8}$/.test(field('DTEND')??'')&&new Set(keys).size===keys.length&&!!field('UID')&&lines.filter(l=>l==='BEGIN:VEVENT').length===1&&
    outside.every(l=>['BEGIN:VCALENDAR','END:VCALENDAR','CALSCALE:GREGORIAN'].includes(l)||l.startsWith('VERSION:')||l.startsWith('PRODID:'))&&
    body.every(l=>allowed.has(l.split(':')[0])||(allDay&&['DTSTART;VALUE=DATE','DTEND;VALUE=DATE'].includes(l.split(':')[0])));
  return {uri,etag,raw,start,end,allDay,editable,reminderMinutes:lines.filter(l=>l==="BEGIN:VEVENT").length===1?simpleReminder(body):null,rule:field("RRULE"),attendees:lines.filter(l=>l==='BEGIN:VEVENT').length===1?declaredAttendees(body):[],recurring:!!(field('RRULE')||field('RDATE')||field('RECURRENCE-ID')),uid:field('UID'),sequence:Number(field('SEQUENCE')??0),title:unescapeText(field('SUMMARY')??'(Untitled event)'),description:unescapeText(field('DESCRIPTION')??''),location:unescapeText(field('LOCATION')??''),rawStart:field('DTSTART')};
}
const two=n=>String(n).padStart(2,'0');
export function dateKey(d){return String(d.getFullYear()).padStart(4,'0')+'-'+two(d.getMonth()+1)+'-'+two(d.getDate());}
export function dateInput(d){return dateKey(d)+'T'+two(d.getHours())+':'+two(d.getMinutes());}
const stamp=(d,allDay)=>allDay?dateKey(d).replaceAll('-',''):d.toISOString().replace(/[-:]/g,'').replace(/\.\d+Z$/,'Z');
export function fold(line){let result='',count=0;const enc=new TextEncoder();for(const ch of line){const n=enc.encode(ch).length;if(count+n>75){result+='\r\n ';count=1;}result+=ch;count+=n;}return result;}
export function validateNewOptions({repeat=null,interval=1,count=2,alarm=null,allDay,start,end},existing){
 if(existing&&(repeat!==null||alarm!==null))throw Error('Repeat and reminder options are available for new events only.');
 if(repeat!==null&&(!['DAILY','WEEKLY'].includes(repeat)||!Number.isInteger(interval)||interval<1||interval>12||!Number.isInteger(count)||count<2||count>365||end-start>31*86400000))throw Error('Choose a valid daily or weekly repeat with 2–365 occurrences.');
 if(alarm!==null&&(allDay||![5,10,15,30,60].includes(alarm)))throw Error('Choose a supported timed reminder.');
}
export function buildEvent({title,start,end,allDay,description='',location='',repeat=null,interval=1,count=2,alarm=null},uid,existing){
 validateNewOptions({repeat,interval,count,alarm,allDay,start,end},existing);
  if(!title.trim()||!Number.isFinite(+start)||!Number.isFinite(+end)||+end<=+start)throw Error('Enter a title and an end after the start.');
  if(existing&&!existing.editable)throw Error('Advanced events are read only.');
  const t=allDay?';VALUE=DATE':'';
  return ['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//GoreeCloud//Calendar//EN','CALSCALE:GREGORIAN','BEGIN:VEVENT','UID:'+escapeText(uid),'DTSTAMP:'+stamp(new Date(),false),'DTSTART'+t+':'+stamp(start,allDay),'DTEND'+t+':'+stamp(end,allDay),'SUMMARY:'+escapeText(title),'DESCRIPTION:'+escapeText(description),'LOCATION:'+escapeText(location),'SEQUENCE:'+(existing?existing.sequence+1:0),...(repeat?['RRULE:FREQ='+repeat+';INTERVAL='+interval+';COUNT='+count]:[]),...(alarm?['BEGIN:VALARM','ACTION:DISPLAY','TRIGGER:-PT'+alarm+'M','DESCRIPTION:Calendar reminder','END:VALARM']:[]),'END:VEVENT','END:VCALENDAR'].map(fold).join('\r\n')+'\r\n';
}
export function calendarName(value){
 const name=value.trim();
 if(!name||Array.from(name).length>120||/[\u0000-\u001f]/.test(name))throw Error('Enter a calendar name of 1–120 characters.');
 return name.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
}
export class CalDav {
  #authorization; #origin; #base; #home; #known=new Set(); #controller=new AbortController();
  nonEventCalendars=0; lastDiscovery=null;
  constructor(user,password,origin=window.location.origin){
    if(!origin.startsWith('https://')||!user||user.includes(':')||!password)throw Error('Use HTTPS and enter valid Radicale credentials.');
    this.#origin=origin;this.#base=origin+'/dav/';
    this.#authorization='Basic '+btoa(String.fromCharCode(...new TextEncoder().encode(user+':'+password)));
  }
  close(){this.#controller.abort();this.#authorization='';}
  async request(method,url,body,headers={}){
    if(new URL(url).origin!==this.#origin||!new URL(url).pathname.startsWith('/dav/'))throw Error('Unsafe calendar URL.');
    const response=await fetch(url,{method,body,headers:{Authorization:this.#authorization,...headers},redirect:'error',cache:'no-store',credentials:'omit',signal:AbortSignal.any([this.#controller.signal,AbortSignal.timeout(25000)])});
    if([401,403].includes(response.status))throw Error('Sign-in failed or access denied.');
    if([409,412].includes(response.status))throw Error('Calendar changed on the server. Refresh before retrying.');
    if(!response.ok)throw Error('CalDAV request failed ('+response.status+').');
    return response;
  }
  async xml(method,url,body,depth='0'){
    const response=await this.request(method,url,body,{'Content-Type':'application/xml; charset=utf-8',Depth:depth});
    const raw=await response.text();
    if(raw.length>8*1024*1024||/<!DOCTYPE|<!ENTITY/i.test(raw))throw Error('Unsafe or oversized XML.');
    const doc=new DOMParser().parseFromString(raw,'application/xml');
    if(doc.querySelector('parsererror'))throw Error('Invalid calendar response.');
    return doc;
  }
  prop(url,body,depth='0'){return this.xml('PROPFIND',url,'<d:propfind xmlns:d="DAV:" xmlns:c="'+CAL+'"><d:prop>'+body+'</d:prop></d:propfind>',depth);}
  href(from,value){return davHref(from,value,this.#origin);}
  async discover(){
    let source=this.#base;
    const r=responses(await this.prop(source,'<d:current-user-principal/><c:calendar-home-set/>'))[0];
    if(!r)throw Error('Calendar discovery returned no resources.');
    let home=val(r,CAL,'calendar-home-set',true);
    const principal=val(r,DAV,'current-user-principal',true);
    if(!home&&principal){source=this.href(source,principal);const p=responses(await this.prop(source,'<c:calendar-home-set/>'))[0];home=p&&val(p,CAL,'calendar-home-set',true);}
    if(!home)throw Error('Calendar home not found.');
    const target=this.href(source,home);
    if(!new URL(target).pathname.endsWith("/"))throw Error("Unexpected calendar home path.");
    const result=[],seen=new Set();let skipped=0;
    for(const row of responses(await this.prop(target,'<d:resourcetype/><d:displayname/><c:supported-calendar-component-set/>','1'))){
      const p=props(row);if(!p.some(x=>first(x,CAL,'calendar')))continue;
      const path=first(row,DAV,'href')?.textContent;if(!path)throw Error('Calendar collection has no resource URL.');
      const uri=this.href(target,path),pathname=new URL(uri).pathname;
      if(!pathname.endsWith('/')||!pathname.startsWith(new URL(target).pathname)||/%2f|%5c/i.test(pathname))throw Error('Unexpected calendar collection path.');
      if(seen.has(uri))continue;seen.add(uri);
      const comp=p.flatMap(x=>all(x,CAL,'comp'));if(comp.length&&!comp.some(x=>x.getAttribute('name')?.toUpperCase()==='VEVENT')){skipped++;continue;}
      result.push({uri,name:val(row,DAV,'displayname')?.trim()||'Calendar'});
    }
    this.#home=target;this.#known=new Set(result.map(c=>c.uri));this.nonEventCalendars=skipped;this.lastDiscovery=new Date();
    return result;
  }
  async createCalendar(name){
    if(!this.#home)throw Error('Calendar discovery is required before creation.');
    const target=new URL('gc-'+crypto.randomUUID().replaceAll('-','')+'/',this.#home).href;
    const escaped=calendarName(name);
    await this.request('MKCALENDAR',target,'<c:mkcalendar xmlns:c="'+CAL+'" xmlns:d="DAV:"><d:set><d:prop><d:displayname>'+escaped+'</d:displayname><c:supported-calendar-component-set><c:comp name="VEVENT"/></c:supported-calendar-component-set></d:prop></d:set></c:mkcalendar>',{'Content-Type':'application/xml; charset=utf-8','If-None-Match':'*'});
    return target;
  }
  async renameCalendar(collection,name){
    if(!this.#known.has(collection.uri))throw Error('Calendar must be discovered before renaming.');
    const escaped=calendarName(name);
    const doc=await this.xml('PROPPATCH',collection.uri,'<d:propertyupdate xmlns:d="DAV:"><d:set><d:prop><d:displayname>'+escaped+'</d:displayname></d:prop></d:set></d:propertyupdate>');
    if(!responses(doc).some(row=>val(row,DAV,'displayname')!==undefined))throw Error('Calendar rename was not confirmed; refresh before retrying.');
  }
  async events(collection){
    const doc=await this.xml('REPORT',collection.uri,'<c:calendar-query xmlns:d="DAV:" xmlns:c="'+CAL+'"><d:prop><d:getetag/><c:calendar-data/></d:prop><c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT"/></c:comp-filter></c:filter></c:calendar-query>','1');
    return responses(doc).flatMap(r=>{const path=first(r,DAV,'href')?.textContent,raw=val(r,CAL,'calendar-data');return path&&raw?[parseEvent(this.href(collection.uri,path),val(r,DAV,'getetag'),raw)]:[];}).sort((a,b)=>(a.start??new Date(8640000000000000))-(b.start??new Date(8640000000000000)));
  }
  async importSimple(collection,event){
    if(!this.#known.has(collection.uri)||!event.editable)throw Error('Calendar import destination or event is invalid.');
    if((await this.events(collection)).some(e=>unescapeText(e.uid??'')===unescapeText(event.uid)))throw Error('Calendar already contains this event UID. Nothing imported.');
    await this.request('PUT',new URL(crypto.randomUUID()+'.ics',collection.uri).href,event.raw,{'Content-Type':'text/calendar; charset=utf-8','If-None-Match':'*'});
  }
  async save(collection,draft,existing){
    const uid=existing?.uid??crypto.randomUUID();
    const url=existing?.uri??new URL(uid+'.ics',collection.uri).href;
    await this.request('PUT',url,buildEvent(draft,uid,existing),{'Content-Type':'text/calendar; charset=utf-8',...(existing?{'If-Match':existing.etag}:{'If-None-Match':'*'})});
  }
  async remove(e){if(!e.editable)throw Error('Advanced events are read only.');await this.request('DELETE',e.uri,undefined,{'If-Match':e.etag});}
}
