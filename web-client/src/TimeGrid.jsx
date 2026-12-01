import React from 'react';
import {dayOnly,weekStart,addDays} from './views.js';
import {layoutDay} from './time-grid.js';
const time=d=>d.toLocaleTimeString(undefined,{hour:'numeric',minute:'2-digit'});
export default function TimeGrid({events,day,week,busy,onEvent,tone=()=>0}){
 const days=Array.from({length:week?7:1},(_,i)=>addDays(week?weekStart(day):dayOnly(day),i));
 const [now,setNow]=React.useState(()=>new Date());React.useEffect(()=>{const timer=setInterval(()=>setNow(new Date()),60000);return ()=>clearInterval(timer);},[]);
 // Finite 15-minute CSS grid; no dynamic inline style (strict CSP).
 return <div className="timeline-scroll"><div className={'timeline '+(week?'timeline-week':'timeline-day')}>
 <div className="timeline-hours"><div>All day</div><div className="timeline-hour-grid">{Array.from({length:24},(_,h)=><div key={h}>{time(new Date(2026,0,1,h))}</div>)}</div></div>
 {days.map(d=>{const {allDay,blocks}=layoutDay(events,d,15);return <div className="timeline-column" key={d.toISOString()}><div className="timeline-allday"><strong>{d.toLocaleDateString(undefined,{weekday:'short',month:'short',day:'numeric'})}</strong>{allDay.slice(0,3).map(e=><button key={e.uri+e.start} className={"tone-"+tone(e)} disabled={busy} onClick={()=>onEvent(e)}>{e.title}</button>)}{allDay.length>3&&<small>+{allDay.length-3} all-day in agenda</small>}{blocks.some(b=>b.lane>=8)&&<small>Dense overlaps: see agenda</small>}</div><div className="timeline-slots">
 {blocks.filter(b=>b.lane<8).map(b=>{const row=Math.min(95,Math.floor(b.start/15)),span=Math.max(1,Math.min(96-row,Math.ceil(b.end/15)-row));return <button key={b.event.uri+':'+b.event.start} className={'time-block time-row-'+row+' time-span-'+span+' time-cols-'+Math.min(b.columns,8)+' time-lane-'+b.lane+' tone-'+tone(b.event)} disabled={busy} onClick={()=>onEvent(b.event)} title={b.event.title+' · '+time(b.event.start)}><strong>{b.event.title}</strong><small>{time(b.event.start)}</small></button>;})}
 {dayOnly(now).getTime()===dayOnly(d).getTime()&&<div aria-label="Current time" className={'time-now time-row-'+Math.floor((now.getHours()*60+now.getMinutes())/15)}/>}
 </div></div>;})}</div></div>;
}
