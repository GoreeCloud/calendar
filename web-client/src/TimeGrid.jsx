import React from 'react';
import {dayOnly,weekStart,addDays} from './views.js';
import {layoutDay,displayGroups} from './time-grid.js';
import {layoutWeek} from './month-board.js';
const time=d=>d.toLocaleTimeString(undefined,{hour:'numeric',minute:'2-digit'});
export default function TimeGrid({events,day,week,threeDays=false,busy,onEvent,onAgenda,tone=()=>0}){
 const count=week?7:threeDays?3:1,first=week?weekStart(day):dayOnly(day);
 const days=Array.from({length:count},(_,i)=>addDays(first,i)),range=week?'timeline-week':threeDays?'timeline-three':'timeline-day';
 const [now,setNow]=React.useState(()=>new Date()),scroll=React.useRef(null);
 const selectedTime=dayOnly(day).getTime();
 const [dateOverflow,setDateOverflow]=React.useState(false);
 React.useLayoutEffect(()=>{const viewport=scroll.current;if(!viewport)return;const measure=()=>setDateOverflow(week&&viewport.scrollWidth>viewport.clientWidth+1);measure();const observer=new ResizeObserver(measure);observer.observe(viewport);return()=>observer.disconnect();},[week,threeDays]);
 function revealSelected(){
  const viewport=scroll.current,cell=viewport?.querySelector('[data-selected-date]');
  if(!viewport||!cell)return;
  const gutter=viewport.querySelector('.timeline-corner').getBoundingClientRect().width;
  const r=viewport.getBoundingClientRect(),c=cell.getBoundingClientRect();
  viewport.scrollLeft+=c.left-r.left-gutter-Math.max(0,(viewport.clientWidth-gutter-c.width)/2);
 }
 function moveDates(direction){const viewport=scroll.current,cell=viewport?.querySelector('.timeline-date-strip strong');if(viewport&&cell)viewport.scrollLeft+=direction*cell.getBoundingClientRect().width;}
 React.useEffect(()=>{const timer=setInterval(()=>setNow(new Date()),60000);return()=>clearInterval(timer);},[]);
 React.useLayoutEffect(()=>{if(scroll.current){const current=new Date();scroll.current.scrollTop=(dayOnly(current).getTime()===selectedTime?Math.max(0,current.getHours()-1):8)*64;revealSelected();}},[selectedTime,week,threeDays]);
 const allDay=layoutWeek(events.filter(e=>e.allDay),first,3,count);
 return <><div className="timeline-navigation" hidden={!week||!dateOverflow}><button type="button" onClick={()=>moveDates(-1)} aria-label="Scroll to earlier dates">‹</button><button type="button" onClick={revealSelected}>Show selected date</button><button type="button" onClick={()=>moveDates(1)} aria-label="Scroll to later dates">›</button></div>
 {allDay.hidden.some(n=>n>0)&&<button type="button" className="all-day-overflow" onClick={onAgenda}>More all-day events in agenda</button>}
 <div className="timeline-scroll" ref={scroll} role="region" aria-label="Calendar time grid" tabIndex={0}>
 <div className={'timeline-header '+range}>
 <div className={'timeline timeline-date-strip '+range}><div className="timeline-corner" aria-hidden="true"/>{days.map(d=><strong key={d.toISOString()} data-selected-date={+d===selectedTime?'true':undefined} aria-label={d.toLocaleDateString(undefined,{dateStyle:'full'})+(+d===selectedTime?' (selected date)':'')}>{d.toLocaleDateString(undefined,{weekday:'short',day:'numeric'})}</strong>)}</div>
 <div className={'timeline timeline-all-day-strip '+range}><small className="all-day-label">All day</small>{allDay.bars.map(b=><button key={b.event.uri+':'+b.event.start} className={'all-day-bar all-col-'+b.first+' span-'+(b.last-b.first+1)+' all-lane-'+b.lane+' tone-'+tone(b.event)} disabled={busy} onClick={click=>onEvent(b.event,click.currentTarget)} title={b.event.title}>{b.event.title}</button>)}</div>
 </div>
 <div className={"timeline-vertical "+range}><div className={'timeline '+range}>
 <div className="timeline-hours"><div className="timeline-hour-grid">{Array.from({length:24},(_,h)=><div key={h}>{time(new Date(2026,0,1,h))}</div>)}</div></div>
 {days.map(d=>{const {blocks}=layoutDay(events,d,15);return <div className="timeline-column" key={d.toISOString()}><div className="timeline-slots">
 {displayGroups(blocks).flatMap(g=>g.dense?[<button type="button" key={'dense-'+g.start} className={'time-block time-block-brief time-dense time-row-'+Math.floor(g.start/15)+' time-span-'+Math.max(1,Math.ceil(g.end/15)-Math.floor(g.start/15))+' time-cols-1 time-lane-0'} onClick={onAgenda} aria-label={g.blocks.length+' overlapping events on '+d.toLocaleDateString(undefined,{dateStyle:'full'})+'; show event list'}><strong>{g.blocks.length} events</strong></button>]:g.blocks.map(b=>{const row=Math.min(95,Math.floor(b.start/15)),span=Math.max(1,Math.min(96-row,Math.ceil(b.end/15)-row));const label=b.event.title+' · '+time(b.event.start)+(b.event.end?' – '+time(b.event.end):'');return <button key={b.event.uri+':'+b.event.start} className={'time-block '+(span===1?'time-block-brief ':span===2?'time-block-compact ':'')+'time-row-'+row+' time-span-'+span+' time-cols-'+Math.min(b.columns,8)+' time-lane-'+b.lane+' tone-'+tone(b.event)} disabled={busy} onClick={click=>onEvent(b.event,click.currentTarget)} title={label} aria-label={label}><strong>{b.event.title}</strong>{span>1&&<small>{time(b.event.start)}</small>}</button>;}))}
 {dayOnly(now).getTime()===dayOnly(d).getTime()&&<div aria-label="Current time" className={'time-now time-row-'+Math.floor((now.getHours()*60+now.getMinutes())/15)}/>}
 </div></div>;})}
 </div></div></div></>;
}
