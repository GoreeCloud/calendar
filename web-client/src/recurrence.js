import {parseDate,dateKey} from './dav.js';
const civil=d=>Date.UTC(d.getFullYear(),d.getMonth(),d.getDate());
export function recurrence(e){
 const lines=e.raw?.replace(/\r?\n[ \t]/g,'').split(/\r?\n/)??[];
 if(e.allDay!==/^\d{8}$/.test(lines.find(l=>/^DTEND[:;]/.test(l))?.split(':').at(-1)??'')||['DTSTART','DTEND'].some(name=>lines.filter(l=>l.startsWith(name+':')||l.startsWith(name+';')).length!==1))return null;
 const rules=lines.filter(l=>l.startsWith('RRULE:'));
 if(rules.length!==1||!e.start||!e.end||e.end<=e.start||lines.filter(l=>l==='BEGIN:VEVENT').length!==1||lines.some(l=>/^(EXRULE|RDATE|RECURRENCE-ID|TZID|BEGIN:VTIMEZONE)([:;]|$)/i.test(l)))return null;
 if(lines.some(l=>/^DT(?:START|END);/.test(l)&&!/^DT(?:START|END);VALUE=DATE:\d{8}$/.test(l)))return null;
 const parts=new Map();
 for(const item of rules[0].slice(6).split(';')){const pair=item.split('=');if(pair.length!==2||parts.has(pair[0])||!['FREQ','INTERVAL','COUNT','UNTIL'].includes(pair[0]))return null;parts.set(...pair);}
 if(['INTERVAL','COUNT'].some(k=>parts.has(k)&&!/^\d+$/.test(parts.get(k))))return null;
 const pattern=e.allDay?/^\d{8}$/:/^\d{8}T\d{6}Z$/,untilValue=parts.get('UNTIL'),until=untilValue===undefined?null:parseDate(untilValue);
 if(untilValue!==undefined&&(!pattern.test(untilValue)||!until||parts.has('COUNT')))return null;
 const excluded=new Set();
 for(const line of lines.filter(l=>/^EXDATE[:;]/i.test(l))){
  const prefix=e.allDay?'EXDATE;VALUE=DATE:':'EXDATE:';
  if(!line.startsWith(prefix))return null;
  for(const value of line.slice(prefix.length).split(',')){
   if(!pattern.test(value)||!parseDate(value)||excluded.size>=4096)return null;
   excluded.add(value);
  }
 }
 const freq=parts.get('FREQ'),interval=Number(parts.get('INTERVAL')??1),count=parts.has('COUNT')?Number(parts.get('COUNT')):null;
 if(!['DAILY','WEEKLY'].includes(freq)||!Number.isInteger(interval)||interval<1||interval>365||(count!==null&&(!Number.isInteger(count)||count<1||count>1000000)))return null;
 return {days:interval*(freq==='WEEKLY'?7:1),count,until,excluded};
}
export function occurrences(e,from,to){
 const r=recurrence(e);if(!r)return [e];
 const ms=86400000;
 if(e.allDay?(civil(e.end)-civil(e.start))/ms>31:e.end-e.start>31*ms)return [e];
 const offset=e.allDay?(civil(from)-civil(e.end))/ms:(from-e.end)/ms;
 let i=Math.max(0,Math.trunc(offset/r.days)-1),out=[];
 const shift=(d,i)=>e.allDay?new Date(d.getFullYear(),d.getMonth(),d.getDate()+i*r.days):new Date(+d+i*r.days*ms);
 for(let steps=0;steps<400;steps++,i++){
  if(r.count!==null&&i>=r.count)break;
  const start=shift(e.start,i),end=shift(e.end,i);
  if(start>=to||(r.until&&start>r.until))break;
  const key=e.allDay?dateKey(start).replaceAll('-',''):start.toISOString().replace(/[-:]/g,'').replace(/\.\d+Z$/,'Z');
  if(r.excluded.has(key))continue;
  if(end>from)out.push({...e,start,end,editable:false,occurrence:true});
 }
 return out;
}
export const expandRange=(events,from,to)=>events.flatMap(e=>occurrences(e,from,to)).sort((a,b)=>(a.start??new Date(8640000000000000))-(b.start??new Date(8640000000000000)));
