import {dayOnly,addDays,overlaps} from './views.js';import {expandRange} from './recurrence.js';
export function layoutDay(events,day,quantum=1){
 const start=dayOnly(day),stop=addDays(start,1),candidates=expandRange(events,start,stop).filter(e=>overlaps(e,start,stop)),allDay=candidates.filter(e=>e.allDay);
 const minute=d=>d.getHours()*60+d.getMinutes(),timed=candidates.filter(e=>!e.allDay).map(event=>{const end=event.end??new Date(+event.start+60000),a=event.start<start?0:minute(event.start),b=end>=stop?1440:minute(end);return {event,start:Math.floor(a/quantum)*quantum,end:Math.min(1440,Math.ceil(Math.max(a+1,b)/quantum)*quantum)};}).sort((a,b)=>a.start-b.start||b.end-a.end);
 let group=[],laneEnds=[],groupEnd=-1;const blocks=[];
 function flush(){for(const b of group)blocks.push({...b,columns:laneEnds.length});group=[];laneEnds=[];groupEnd=-1;}
 for(const b of timed){if(group.length&&b.start>=groupEnd)flush();let lane=laneEnds.findIndex(end=>end<=b.start);if(lane<0){lane=laneEnds.length;laneEnds.push(b.end);}else laneEnds[lane]=b.end;group.push({...b,lane});groupEnd=Math.max(groupEnd,b.end);}
 flush();return {allDay,blocks};
}

// Connected overlap groups retain their occupied time interval. Dense groups
// become a single navigation summary; original events remain in the agenda.
export function displayGroups(blocks,threshold=3){
 const groups=[];let current=[],end=-1;
 function flush(){if(current.length){groups.push({start:current[0].start,end,blocks:current,dense:current.some(b=>b.columns>=threshold)});current=[];end=-1;}}
 for(const b of blocks){if(current.length&&b.start>=end)flush();current.push(b);end=Math.max(end,b.end);}
 flush();return groups;
}
