import {addDays,overlaps} from './views.js';
import {expandRange} from './recurrence.js';
export function layoutWeek(events,first,lanes=3,days=7){
 if(!Number.isInteger(days)||days<1||days>7)throw Error("Invalid day range.");
 const candidates=expandRange(events,first,addDays(first,days)).filter(e=>overlaps(e,first,addDays(first,days)));
 candidates.sort((a,b)=>Number(b.allDay)-Number(a.allDay)||a.start-b.start||String(a.uri).localeCompare(String(b.uri)));
 const masks=Array(lanes).fill(0),counts=Array(days).fill(0),hidden=Array(days).fill(0),bars=[];
 for(const event of candidates){
  const cells=Array.from({length:days},(_,i)=>i).filter(i=>overlaps(event,addDays(first,i),addDays(first,i+1)));
  if(!cells.length)continue;
  let mask=0;for(const i of cells){mask|=1<<i;counts[i]++;}
  const lane=masks.findIndex(used=>(used&mask)===0);
  if(lane<0){for(const i of cells)hidden[i]++;continue;}
  masks[lane]|=mask;bars.push({event,first:cells[0],last:cells.at(-1),lane});
 }
 return {bars,counts,hidden};
}
