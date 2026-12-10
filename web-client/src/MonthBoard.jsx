import React from 'react';
import {addDays,weekStart} from './views.js';
import {dateKey} from './dav.js';
import {layoutWeek} from './month-board.js';
const fmt=d=>d.toLocaleDateString(undefined,{dateStyle:'full'});
export default function MonthBoard({month,day,events,busy,onDay,onMore,onEvent,tone=()=>0}){
 const first=weekStart(month),weeks=Math.ceil((month.getDay()+new Date(month.getFullYear(),month.getMonth()+1,0).getDate())/7);
 return <section className="panel month board"><div className="month-head"><button aria-label="Previous month" onClick={()=>onDay(new Date(month.getFullYear(),month.getMonth()-1,1))}>‹</button><input className="month-select" aria-label="Choose month and year" type="month" value={dateKey(month).slice(0,7)} onChange={e=>{if(/^\d{4}-\d{2}$/.test(e.target.value))onDay(new Date(e.target.value+"-01T00:00:00"));}}/><button aria-label="Next month" onClick={()=>onDay(new Date(month.getFullYear(),month.getMonth()+1,1))}>›</button></div>
 <div className="board-weekdays">{Array.from({length:7},(_,i)=><div className="weekday" key={i}>{addDays(first,i).toLocaleDateString(undefined,{weekday:'short'})}</div>)}</div>
 {Array.from({length:weeks},(_,w)=>{const start=addDays(first,w*7),{bars,counts,hidden}=layoutWeek(events,start);return <div className="board-week" key={dateKey(start)}>
 {Array.from({length:7},(_,i)=>{const d=addDays(start,i);return <button key={i} className={'board-day col-'+i+(d.getMonth()!==month.getMonth()?' muted':'')+(dateKey(d)===dateKey(new Date())?' today':'')} aria-pressed={dateKey(d)===dateKey(day)} aria-label={fmt(d)+', '+counts[i]+' events'} onClick={()=>onDay(d)}>{d.getDate()}</button>;})}
 {bars.map(({event,first,last,lane})=><button key={event.uri+':'+event.start.toISOString()} className={'board-bar col-'+first+' span-'+(last-first+1)+' lane-'+lane+' tone-'+tone(event)+(event.allDay?' all-day':'')} disabled={busy} onClick={click=>onEvent(event,click.currentTarget)} title={event.title} aria-label={event.title+', '+fmt(event.start)}>{event.title}</button>)}
 {hidden.map((n,i)=>n>0?<button key={i} className={'board-more col-'+i} aria-label={'Show '+n+' more events on '+fmt(addDays(start,i))} onClick={()=>onMore(addDays(start,i))}>+{n}</button>:null)}
 </div>;})}</section>;
}
