import {expandRange} from './recurrence.js';
export const dayOnly=d=>new Date(d.getFullYear(),d.getMonth(),d.getDate());
export const addDays=(d,n)=>new Date(d.getFullYear(),d.getMonth(),d.getDate()+n);
export const weekStart=d=>addDays(d,-d.getDay());
export const overlaps=(e,start,stop)=>!!e.start&&e.start<stop&&(e.end??new Date(+e.start+60000))>start;
export const occurs=(e,d)=>overlaps(e,dayOnly(d),addDays(d,1));
export const matchesEvent=(e,q)=>q.trim().toLowerCase().split(/\s+/).filter(Boolean).every(term=>[e.title,e.location,e.description].join(' ').toLowerCase().includes(term));
export function viewEvents(events,view,day,search,now=new Date()){
 const filtered=events.filter(e=>matchesEvent(e,search));
 if(search.trim()||view==='Agenda')return filtered;
 if(view==='Schedule')return expandRange(filtered,now,addDays(now,90)).filter(e=>e.start&&(e.end??new Date(+e.start+60000))>now);
 const start=view==='Week'?weekStart(day):dayOnly(day);
 const stop=addDays(start,view==='Week'?7:view==='3 days'?3:1);return expandRange(filtered,start,stop).filter(e=>overlaps(e,start,stop));
}
export function stepDate(day,view,delta){
 if(view==='Day')return addDays(day,delta);
 if(view==='3 days')return addDays(day,3*delta);
 if(view==='Week')return addDays(day,7*delta);
 if(view==='Year')return new Date(day.getFullYear()+delta,0,1);
 return new Date(day.getFullYear(),day.getMonth()+delta,1);
}
