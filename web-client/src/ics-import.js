import {parseEvent} from './dav.js';
export const maxImportBytes=256*1024;
export function parseImport(bytes){
 if(!bytes.length||bytes.length>maxImportBytes)throw Error('Calendar file must be at most 256 KiB.');
 let raw;try{raw=new TextDecoder('utf-8',{fatal:true}).decode(bytes);}catch{throw Error('Invalid UTF-8 calendar file.');}
 if(raw.replace(/\r\n/g,'\n').includes('\r')||raw.includes('\0'))throw Error('Invalid calendar file.');
 const e=parseEvent('https://fixture.invalid/import.ics','"import"',raw),lines=raw.replace(/\r?\n[ \t]/g,'').split(/\r?\n/).filter(Boolean);
 if(lines[0]!=='BEGIN:VCALENDAR'||lines.at(-1)!=='END:VCALENDAR'||lines.filter(l=>l==='BEGIN:VCALENDAR').length!==1||lines.filter(l=>l==='END:VCALENDAR').length!==1||lines.filter(l=>l==='END:VEVENT').length!==1||lines.filter(l=>l==='VERSION:2.0').length!==1||!e.editable||!e.uid||e.uid.length>255||/[\x00-\x1f\x7f]/.test(e.uid)||!e.title.trim())throw Error('Calendar import supports one simple, valid iCalendar 2.0 event.');
 return e;
}
