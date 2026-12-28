const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const context = vm.createContext({})
vm.runInContext(fs.readFileSync('State.js','utf8'),context)
const {initial,reduce,project,normalizeOutput,scrollTarget} = context
const plain = o => JSON.parse(JSON.stringify(o))
const options = {enabledActive:true,enabledPopulated:true,maxIcons:3}
const A = '\\\\.\\DISPLAY1', B = '\\\\.\\DISPLAY2'
const workspaces = [
 {id:4294967297,idx:1,output:A,is_active:true,is_focused:true,active_window_id:100},
 {id:4294967298,idx:2,output:A,is_active:false,is_focused:false,name:'dev'},
 {id:8589934593,idx:1,output:B,is_active:true,is_focused:false},
 {id:8589934594,idx:2,output:B,is_active:false,is_focused:false}
]
const windows = [
 {id:100,workspace_id:4294967297,is_focused:true,app_id:'notepad.exe'},
 {id:101,workspace_id:4294967297,is_focused:false,app_id:'NOTEPAD.EXE'},
 {id:102,workspace_id:8589934593,is_focused:false,app_id:'calc.exe',is_floating:true}
]
const event = (type,data)=>({type,data})
const seed=()=>reduce(reduce(initial(),event('workspaces_changed',{workspaces})),event('windows_changed',{windows}))
test('initial snapshots independently gate readiness',()=>{
 let s=initial(); assert.equal(s.gotWindows,false)
 s=reduce(s,event('windows_changed',{windows})); assert.equal(s.gotWorkspaces,false)
 s=reduce(s,event('workspaces_changed',{workspaces}));assert.equal(s.gotWindows&&s.gotWorkspaces,true)
})
test('monitor names, exact IDs, active versus focused',()=>{
 assert.equal(normalizeOutput(A),'display1')
 const r=project(seed(),'DISPLAY2',true,false,options,[])
 assert.deepEqual(plain(r.map(x=>x.id)),[8589934593,8589934594])
 assert.equal(r[0].status,'active_populated')
 assert.equal(scrollTarget(r,B,-120),8589934594)
 assert.equal(project(seed(),'missing',true,false,options,[]).length,0)
})
test('activation changes only the target monitor and global focus',()=>{
 let s=reduce(seed(), event('workspace_activated',{id:8589934594,focused:true}))
 assert.equal(s.workspaces[0].is_active,true);assert.equal(s.workspaces[0].is_focused,false)
 assert.equal(s.workspaces[2].is_active,false)
 assert.equal(s.workspaces[3].is_focused,true)
 s=reduce(s,event('workspace_activated',{id:4294967298,focused:false}))
 assert.equal(s.workspaces[1].is_active,true); assert.equal(s.workspaces[3].is_focused,true)
})
test('window move, update, closure, focus and urgency',()=>{
 let s=seed()
 s=reduce(s,event('window_opened_or_changed',{window:{...windows[0],workspace_id:4294967298}}))
 assert.equal(project(s,A,true,false,options,[])[1].windowCount,1)
 s=reduce(s,event('window_focus_changed',{id:null}))
 assert.equal(s.windows.some(w=>w.is_focused),false)
 s=reduce(s,event('workspace_urgency_changed',{id:4294967298,urgent:true}))
 assert.equal(project(s,A,true,false,options,[])[1].urgent,true)
 s=reduce(s,event('window_closed',{id:100}))
 assert.equal(project(s,A,true,false,options,[])[1].windowCount,0)
})
test('empty workspace filtering preserves active workspace and dynamic reorder',()=>{
 let s=seed()
 assert.equal(project(s,A,true,true,options,[]).length,1)
 s=reduce(s,event('workspaces_changed',{workspaces:[{...workspaces[1],idx:1,is_active:true}, {...workspaces[0],idx:2,is_active:false,is_focused:false}]}))
 assert.deepEqual(plain(project(s,A,true,true,options,[]).map(w=>w.id)),[4294967298,4294967297])
})
test('icon reuse, deduplication, active prioritization, floating filter',()=>{
 const native=[{hwnd:100,icon:'image://native/100'},{hwnd:101,icon:'image://native/101'},{hwnd:102,icon:'image://native/102'}]
 let r=project(seed(),A,true,false,{...options,hideDuplicates:true},native)
 assert.deepEqual(plain(r[0].icons),[{source:'image://native/100'}])
 r=project(seed(),B,true,false,{...options,hideFloating:true},native)
 assert.equal(r[0].icons.length,0)
 assert.equal(r[0].windowCount,1)
})
test('unknown messages ignored, snapshot replaced on reconnect',()=>{
 const s=seed()
 assert.equal(reduce(s,event('unhandled',{})),s)
 assert.equal(initial().workspaces.length,0)
 assert.equal(reduce(s,event('workspaces_changed',{workspaces:[]})).workspaces.length,0)
})
test('friendly monitor names resolve on single output or explicit mapping',()=>{
 const {resolveOutput} = context
 assert.equal(resolveOutput(workspaces.slice(0,2),'HyperVMonitor',''),'display1')
 assert.equal(resolveOutput(workspaces,'DELL (2)','DISPLAY2'),'display2')
 assert.equal(resolveOutput(workspaces,'DISPLAY1',''),'display1')
 assert.equal(resolveOutput(workspaces,'unknown',''),'unknown')
})

test('Qt QVariantList-style snapshot sequences are accepted',()=>{
 const seq = xs => Object.assign({length:xs.length},xs)
 let s = reduce(initial(),event('workspaces_changed',{workspaces:seq(workspaces)}))
 s = reduce(s,event('windows_changed',{windows:seq(windows)}))
 assert.equal(s.gotWorkspaces&&s.gotWindows,true)
 assert.equal(s.workspaces.length,4)
 assert.equal(project(s,A,true,false,options,seq([{hwnd:100,icon:'icon'}]))[0].icons.length,1)
})
