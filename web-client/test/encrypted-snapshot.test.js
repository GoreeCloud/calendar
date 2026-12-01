import test from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';import {encryptSnapshot,decryptSnapshot,maxSnapshotBytes} from '../src/encrypted-snapshot.js';
const fixture=JSON.parse(readFileSync(new URL('../../test/fixtures/encrypted-snapshot-v1.json',import.meta.url),'utf8')),pass=fixture.passphrase,clear=Uint8Array.from(Buffer.from(fixture.plaintext,'base64')),envelope=Uint8Array.from(Buffer.from(fixture.envelope,'base64'));
test('independent fixture decrypts, wrong passphrase and tampering fail',async()=>{
 assert.deepEqual(await decryptSnapshot(envelope,pass),clear);
 const header=envelope.slice();header[10]^=1;await assert.rejects(decryptSnapshot(header,pass));
 const tag=envelope.slice();tag[tag.length-1]^=1;await assert.rejects(decryptSnapshot(tag,pass));
 await assert.rejects(decryptSnapshot(envelope,'different synthetic passphrase'));
});
test('fresh salt/nonce, roundtrip and bounded inputs',async()=>{
 const a=await encryptSnapshot(clear,pass),b=await encryptSnapshot(clear,pass);assert.notDeepEqual(a.slice(9,37),b.slice(9,37));assert.deepEqual(await decryptSnapshot(a,pass),clear);
 const version=envelope.slice();version[8]=2;await assert.rejects(decryptSnapshot(version,pass));
 await assert.rejects(decryptSnapshot(new Uint8Array(52),pass));await assert.rejects(encryptSnapshot(new Uint8Array(maxSnapshotBytes+1),pass));await assert.rejects(encryptSnapshot(clear,'short'));
});
