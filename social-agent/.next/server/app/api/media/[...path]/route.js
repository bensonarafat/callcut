(()=>{var e={};e.id=968,e.ids=[968],e.modules={511:(e,t,r)=>{"use strict";r.r(t),r.d(t,{patchFetch:()=>g,routeModule:()=>h,serverHooks:()=>y,workAsyncStorage:()=>u,workUnitAsyncStorage:()=>x});var i={};r.r(i),r.d(i,{GET:()=>f,dynamic:()=>d});var s=r(6559),o=r(8088),n=r(7719),a=r(3024),l=r.n(a),c=r(2190),p=r(745);let d="force-dynamic";async function f(e,t){let{path:r}=await t.params,i=r.map(decodeURIComponent).join("/"),s=(0,p.j1)(i);if(!s)return c.NextResponse.json({error:"Media file not found"},{status:404});let o=e.headers.get("range");if(o){let e=o.match(/bytes=(\d+)-(\d*)/);if(e){let t=parseInt(e[1],10),r=e[2]?Math.min(s.size-1,parseInt(e[2],10)):s.size-1,i=r-t+1,o=l().openSync(s.absolutePath,"r"),n=Buffer.alloc(i);return l().readSync(o,n,0,i,t),l().closeSync(o),new c.NextResponse(n,{status:206,headers:{"Content-Type":s.contentType,"Content-Range":`bytes ${t}-${r}/${s.size}`,"Accept-Ranges":"bytes","Content-Length":String(i),"Cache-Control":"public, max-age=3600"}})}}let n=l().readFileSync(s.absolutePath);return new c.NextResponse(n,{status:200,headers:{"Content-Type":s.contentType,"Content-Length":String(s.size),"Accept-Ranges":"bytes","Cache-Control":"public, max-age=3600"}})}let h=new s.AppRouteRouteModule({definition:{kind:o.RouteKind.APP_ROUTE,page:"/api/media/[...path]/route",pathname:"/api/media/[...path]",filename:"route",bundlePath:"app/api/media/[...path]/route"},resolvedPagePath:"/Users/bensonarafat/saas/social-agent/src/app/api/media/[...path]/route.ts",nextConfigOutput:"",userland:i}),{workAsyncStorage:u,workUnitAsyncStorage:x,serverHooks:y}=h;function g(){return(0,n.patchFetch)({workAsyncStorage:u,workUnitAsyncStorage:x})}},745:(e,t,r)=>{"use strict";r.d(t,{$B:()=>u,RJ:()=>f,XH:()=>g,_D:()=>x,hn:()=>d,j1:()=>y,ng:()=>h});var i=r(3024),s=r.n(i),o=r(6760),n=r.n(o),a=r(7598),l=r.n(a);let c=n().join(process.cwd(),".data"),p=n().join(c,"media");function d(){return s().mkdirSync(c,{recursive:!0}),s().mkdirSync(p,{recursive:!0}),{dataRoot:c,mediaRoot:p}}function f(e){let t=e.replace(/^\/+/,"").replace(/\.\./g,"");return n().join(p,t)}function h(e){let t=process.env.R2_PUBLIC_URL?.trim();return t&&u()?`${t.replace(/\/$/,"")}/${e.replace(/^\/+/,"")}`:`/api/media/${e.replace(/^\/+/,"").split("/").map(encodeURIComponent).join("/")}`}function u(){return!!(process.env.R2_ACCOUNT_ID&&process.env.R2_ACCESS_KEY_ID&&process.env.R2_SECRET_ACCESS_KEY&&process.env.R2_BUCKET_NAME)}async function x(e){d();let t=e.extension.replace(/^\./,""),r=e.customKey||`${e.folder}/${l().randomUUID()}.${t}`,i=f(r);return s().mkdirSync(n().dirname(i),{recursive:!0}),s().writeFileSync(i,e.buffer),{storageKey:r,absolutePath:i,publicUrl:h(r)}}function y(e){let t=f(e);if(!s().existsSync(t))return null;let r=s().statSync(t);if(!r.isFile())return null;let i=n().extname(t).toLowerCase();return{absolutePath:t,size:r.size,contentType:({".mp4":"video/mp4",".mov":"video/quicktime",".webm":"video/webm",".png":"image/png",".jpg":"image/jpeg",".jpeg":"image/jpeg",".webp":"image/webp",".svg":"image/svg+xml",".mp3":"audio/mpeg",".wav":"audio/wav"})[i]||"application/octet-stream"}}function g(e){let{title:t,subtitle:r,tag:i,bgStart:s,bgEnd:o,accent:n,shape:a}=e,l="sneaker"===a?`<g transform="translate(150 250)">
          <ellipse cx="260" cy="340" rx="220" ry="34" fill="rgba(0,0,0,0.45)"/>
          <path d="M40 270 C90 210, 170 155, 250 150 C310 146, 360 190, 445 215 C490 228, 515 262, 505 292 C495 316, 440 326, 360 326 L85 326 C40 326, 22 296, 40 270 Z" fill="#181B20" stroke="${n}" stroke-width="5"/>
          <path d="M88 286 L472 286 C485 286, 495 298, 488 310 C480 322, 445 326, 360 326 L88 326 C64 326, 62 286, 88 286 Z" fill="${n}"/>
          <path d="M165 210 L295 246 L230 264 L132 238 Z" fill="${n}" opacity="0.9"/>
          <circle cx="385" cy="256" r="14" fill="#0C0E10" stroke="${n}" stroke-width="3"/>
          <path d="M210 152 L255 112 L310 142" fill="none" stroke="#E2E8F0" stroke-width="7" stroke-linecap="round"/>
        </g>`:"frame"===a?`<g transform="translate(120 200)">
          <rect x="0" y="0" width="560" height="390" rx="28" fill="#0F1217" stroke="${n}" stroke-width="3"/>
          <line x1="0" y1="265" x2="560" y2="265" stroke="${n}" stroke-width="2" opacity="0.6"/>
          <circle cx="420" cy="125" r="56" fill="${n}" opacity="0.22"/>
          <circle cx="420" cy="125" r="28" fill="${n}"/>
          <path d="M40 265 L140 165 L230 225 L340 135 L460 265 Z" fill="#1E2530"/>
          <rect x="34" y="294" width="170" height="14" rx="7" fill="${n}" opacity="0.8"/>
          <rect x="34" y="324" width="320" height="10" rx="5" fill="#475569"/>
        </g>`:"founder"===a?`<g transform="translate(200 180)">
          <circle cx="200" cy="200" r="195" fill="rgba(255,255,255,0.04)" stroke="${n}" stroke-width="3"/>
          <circle cx="200" cy="146" r="68" fill="#1F242D" stroke="${n}" stroke-width="4"/>
          <path d="M90 328 C108 250, 292 250, 310 328" fill="#1F242D" stroke="${n}" stroke-width="4" stroke-linecap="round"/>
          <rect x="135" y="346" width="130" height="28" rx="14" fill="${n}"/>
          <text x="200" y="365" text-anchor="middle" font-family="system-ui, sans-serif" font-size="13" font-weight="700" fill="#0C0E10">VOICE LOCKED</text>
        </g>`:"logo"===a?`<g transform="translate(220 220)">
          <rect x="40" y="40" width="280" height="280" rx="64" fill="#12151B" stroke="${n}" stroke-width="6"/>
          <path d="M125 110 L255 180 L125 250 Z" fill="${n}"/>
          <circle cx="258" cy="112" r="22" fill="#22D3EE"/>
        </g>`:`<g transform="translate(110 210)">
          <rect x="0" y="0" width="580" height="360" rx="28" fill="#12151B" stroke="${n}" stroke-width="3"/>
          <rect x="38" y="42" width="220" height="22" rx="11" fill="${n}"/>
          <rect x="38" y="92" width="490" height="18" rx="9" fill="#CBD5E1" opacity="0.85"/>
          <rect x="38" y="128" width="420" height="18" rx="9" fill="#94A3B8" opacity="0.65"/>
          <rect x="38" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="${n}" stroke-width="2"/>
          <rect x="212" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="#22D3EE" stroke-width="2"/>
          <rect x="386" y="210" width="150" height="96" rx="16" fill="#1D222C" stroke="#A78BFA" stroke-width="2"/>
        </g>`,c=`<svg xmlns="http://www.w3.org/2000/svg" width="800" height="800" viewBox="0 0 800 800">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="${s}"/>
      <stop offset="100%" stop-color="${o}"/>
    </linearGradient>
    <radialGradient id="glow" cx="50%" cy="42%" r="52%">
      <stop offset="0%" stop-color="${n}" stop-opacity="0.24"/>
      <stop offset="100%" stop-color="${n}" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="800" height="800" fill="url(#bg)"/>
  <rect width="800" height="800" fill="url(#glow)"/>
  <g opacity="0.12" stroke="#FFFFFF" stroke-width="1">
    <line x1="0" y1="200" x2="800" y2="200"/>
    <line x1="0" y1="400" x2="800" y2="400"/>
    <line x1="0" y1="600" x2="800" y2="600"/>
    <line x1="200" y1="0" x2="200" y2="800"/>
    <line x1="400" y1="0" x2="400" y2="800"/>
    <line x1="600" y1="0" x2="600" y2="800"/>
  </g>
  <rect x="44" y="44" width="180" height="44" rx="22" fill="rgba(12,14,16,0.82)" stroke="${n}" stroke-width="2"/>
  <text x="134" y="72" text-anchor="middle" font-family="ui-monospace, SFMono-Regular, monospace" font-size="20" font-weight="700" fill="${n}">${i}</text>
  ${l}
  <text x="48" y="698" font-family="system-ui, -apple-system, sans-serif" font-size="38" font-weight="800" fill="#F8FAFC">${m(t)}</text>
  <text x="48" y="742" font-family="system-ui, -apple-system, sans-serif" font-size="22" font-weight="500" fill="#94A3B8">${m(r)}</text>
</svg>`;return Buffer.from(c,"utf8")}function m(e){return e.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;")}},846:e=>{"use strict";e.exports=require("next/dist/compiled/next-server/app-page.runtime.prod.js")},3024:e=>{"use strict";e.exports=require("node:fs")},3033:e=>{"use strict";e.exports=require("next/dist/server/app-render/work-unit-async-storage.external.js")},3295:e=>{"use strict";e.exports=require("next/dist/server/app-render/after-task-async-storage.external.js")},4870:e=>{"use strict";e.exports=require("next/dist/compiled/next-server/app-route.runtime.prod.js")},6487:()=>{},6760:e=>{"use strict";e.exports=require("node:path")},7598:e=>{"use strict";e.exports=require("node:crypto")},8335:()=>{},9294:e=>{"use strict";e.exports=require("next/dist/server/app-render/work-async-storage.external.js")}};var t=require("../../../../webpack-runtime.js");t.C(e);var r=e=>t(t.s=e),i=t.X(0,[719,580],()=>r(511));module.exports=i})();