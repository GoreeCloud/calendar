export function exportBytes(event){
 const raw=event.raw,bytes=new TextEncoder().encode(raw??'');
 const lines=(raw??'').replace(/\r?\n[ \t]/g,'').split(/\r?\n/).filter(Boolean);
 if(bytes.length>1024*1024||lines[0]!=='BEGIN:VCALENDAR'||lines.at(-1)!=='END:VCALENDAR'||!lines.includes('BEGIN:VEVENT'))throw Error('This calendar resource cannot be exported safely.');
 return bytes;
}
export function downloadResource(event){
 const url=URL.createObjectURL(new Blob([exportBytes(event)],{type:'text/calendar;charset=utf-8'}));
 const link=document.createElement('a');link.href=url;link.download='calendar-event.ics';
 document.body.append(link);link.click();link.remove();setTimeout(()=>URL.revokeObjectURL(url),1000);
}
