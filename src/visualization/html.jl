# The interactive renderer of a `ModelView`: the SVG picture in a window to zoom and to move. It is one piece of HTML with a small
# script and no download. The picture is an `img`, and the script replaces it by the SVG in the page. A page that removes scripts and
# SVG, such as Jupyter for a notebook that the reader did not run, then shows the plain picture.

import Base64

const HTML_VIEW_COUNTER = Threads.Atomic{Int}(0)

# The SVG has the colors of the light mode. The rules of `gppl-dark` replace each of them, so a new color in `svg.jl` needs a rule here.
const HTML_VIEW_STYLE = """
.gppl-view{position:relative;border:1px solid #d0d7de;border-radius:8px;background:#fff;overflow:hidden;max-width:100%}
.gppl-view svg,.gppl-view img{display:block;max-width:100%;margin:0 auto}
.gppl-view.gppl-live svg{width:100%;height:100%;cursor:grab;touch-action:pan-y;user-select:none;-webkit-user-select:none}
.gppl-view.gppl-drag svg{cursor:grabbing}
.gppl-view .gppl-tools{display:none;position:absolute;top:8px;right:8px;gap:4px}
.gppl-view.gppl-live .gppl-tools{display:flex}
.gppl-view.gppl-bar{padding-top:40px}
.gppl-view svg:focus-visible{outline:2px solid #0969da;outline-offset:-2px}
.gppl-view .gppl-note{display:none;position:absolute;left:8px;right:8px;bottom:8px;padding:6px 10px;font:13px/1.4 system-ui,sans-serif;white-space:pre-wrap;color:#1f2328;background:#f6f8fa;border:1px solid #d0d7de;border-radius:6px}
.gppl-view .gppl-note.gppl-on{display:block}
.gppl-view .gppl-tools button{all:unset;box-sizing:border-box;min-width:28px;height:28px;padding:0 7px;text-align:center;line-height:26px;font:14px/26px system-ui,sans-serif;color:#1f2328;background:#f6f8fa;border:1px solid #d0d7de;border-radius:6px;cursor:pointer}
.gppl-view .gppl-tools button:hover{background:#eaeef2}
.gppl-view .gppl-tools button:focus-visible{outline:2px solid #0969da}
.gppl-view [data-node],.gppl-view [data-from]{transition:opacity .12s}
.gppl-view.gppl-focus [data-node]:not(.gppl-on),.gppl-view.gppl-focus [data-from]:not(.gppl-on){opacity:.18}
.gppl-view.gppl-dark{background:#0d1117;border-color:#30363d}
.gppl-dark .gppl-note{color:#e6edf3;background:#21262d;border-color:#30363d}
.gppl-dark .gppl-tools button{color:#e6edf3;background:#21262d;border-color:#30363d}
.gppl-dark .gppl-tools button:hover{background:#30363d}
.gppl-dark svg [fill=\"#ffffff\"]:not(text){fill:#0d1117}
.gppl-dark svg [stroke=\"#ffffff\"]{stroke:#0d1117}
.gppl-dark svg [fill=\"#ddf4ff\"]{fill:#0c2d4a}
.gppl-dark svg [stroke=\"#0969da\"]{stroke:#4493f8}
.gppl-dark svg [fill=\"#d0d7de\"]{fill:#3d444d}
.gppl-dark svg [stroke=\"#1f2328\"]{stroke:#c9d1d9}
.gppl-dark svg [fill=\"#1f2328\"]{fill:#e6edf3}
.gppl-dark svg [fill=\"#57606a\"]{fill:#9198a1}
.gppl-dark svg [stroke=\"#8d96a0\"]{stroke:#656c76}
.gppl-dark svg [stroke=\"#6e7781\"]{stroke:#8b949e}
.gppl-dark svg [fill=\"#6e7781\"]{fill:#8b949e}
.gppl-dark svg [stroke=\"#8250df\"]{stroke:#ab7df8}
.gppl-dark svg [fill=\"#8250df\"]{fill:#ab7df8}
.gppl-dark svg [fill=\"#fff1e5\"]{fill:#4a2a10}
.gppl-dark svg [fill=\"#bc4c00\"]{fill:#ffa657}
.gppl-dark svg [stroke=\"#bc4c00\"]{stroke:#ffa657}
.gppl-dark svg [fill=\"#ffeff7\"]{fill:#42182f}
.gppl-dark svg [fill=\"#bf3989\"]{fill:#ff8bc7}
.gppl-dark svg [stroke=\"#bf3989\"]{stroke:#ff8bc7}
.gppl-dark svg [stroke=\"#1a7f37\"]{stroke:#3fb950}
.gppl-dark svg [fill=\"#1a7f37\"]{fill:#3fb950}
.gppl-dark svg [fill=\"#0a5cff\"]{fill:#5b93ff}
.gppl-dark svg [stroke=\"#0a5cff\"]{stroke:#5b93ff}
.gppl-dark svg [fill=\"#e6261f\"]{fill:#ff6a61}
.gppl-dark svg [stroke=\"#e6261f\"]{stroke:#ff6a61}
.gppl-dark svg [fill=\"#00915a\"]{fill:#35c488}
.gppl-dark svg [stroke=\"#00915a\"]{stroke:#35c488}
.gppl-dark svg [fill=\"#c47f00\"]{fill:#ffb400}
.gppl-dark svg [stroke=\"#c47f00\"]{stroke:#ffb400}
.gppl-dark svg [fill=\"#8a3ffc\"]{fill:#b58cff}
.gppl-dark svg [stroke=\"#8a3ffc\"]{stroke:#b58cff}
.gppl-dark svg [fill=\"#00889e\"]{fill:#3cc7dd}
.gppl-dark svg [stroke=\"#00889e\"]{stroke:#3cc7dd}
"""

# `ID` is the id of the window. The view box of the SVG is the only state.
const HTML_VIEW_SCRIPT = raw"""
(function(){
const root=document.getElementById("ID");if(!root||root.classList.contains("gppl-live"))return;
const img=root.querySelector("img");const code=new TextDecoder().decode(Uint8Array.from(atob(img.src.split(",")[1]),c=>c.charCodeAt(0)));
const parsed=new DOMParser().parseFromString(code,"image/svg+xml");if(parsed.querySelector("parsererror"))return;
const svg=document.importNode(parsed.documentElement,true);
// Two pictures on a page must not share the ids of the arrowheads: a hidden picture would hide the arrowheads of the others
svg.querySelectorAll("marker").forEach(m=>{const id=m.id,own=id+"-ID";m.id=own;svg.querySelectorAll(`[marker-end="url(#${id})"]`).forEach(e=>e.setAttribute("marker-end",`url(#${own})`))});
svg.setAttribute("role","group");svg.setAttribute("aria-label",img.alt+". Arrow keys move the picture, + and - zoom, 0 shows the complete model.");svg.setAttribute("tabindex","0");
img.replaceWith(svg);
// The two drawings of the constraints: areas around the variables that stay joint, or factors that are cut into their clusters
const parts=[...svg.querySelectorAll("[data-constraints]")],splitTitle="Cut each factor into the clusters of the constraints";let cutted=false;
const split=()=>{cutted=!cutted;parts.forEach(e=>{if((e.dataset.constraints==="clusters")===cutted)e.removeAttribute("display");else e.setAttribute("display","none")});
const e=root.querySelector("[data-act=split]");e.textContent=cutted?"Areas":"Clusters";e.title=cutted?"Show the variables that stay joint as areas":splitTitle;e.setAttribute("aria-label",e.title);bar()};
const tools=document.createElement("div");tools.className="gppl-tools";root.appendChild(tools);
[["in","+","Zoom in (Ctrl or ⌘ and scroll)"],["out","−","Zoom out"],["fit","Fit","Show the complete model"],["save","↓ SVG","Download the complete picture as an SVG file"],...(parts.length?[["split","Clusters",splitTitle]]:[])].forEach(([act,text,title])=>{
const e=document.createElement("button");e.dataset.act=act;e.textContent=text;e.title=title;e.setAttribute("aria-label",title);tools.appendChild(e)});
const b=svg.viewBox.baseVal;const home={x:b.x,y:b.y,w:b.width,h:b.height};let v={...home};
const height=Math.min(home.h,560);root.style.height=height+"px";root.classList.add("gppl-live");
const draw=()=>svg.setAttribute("viewBox",[v.x,v.y,v.w,v.h].join(" "));
// A page with light text is in the dark mode. This works for each page that sets its colors, and follows a change of its theme.
const paint=document.createElement("canvas").getContext("2d",{willReadFrequently:true});const page=new AbortController(),watch=[];
const theme=()=>{if(!root.isConnected){page.abort();watch.forEach(o=>o.disconnect());return}
paint.fillStyle=getComputedStyle(root.parentElement).color;paint.fillRect(0,0,1,1);const [r,g,b]=paint.getImageData(0,0,1,1).data;root.classList.toggle("gppl-dark",.299*r+.587*g+.114*b>140)};
const later=()=>{theme();setTimeout(theme,300)};
theme();addEventListener("load",later,{signal:page.signal});matchMedia("(prefers-color-scheme: dark)").addEventListener("change",later,{signal:page.signal});
[document.documentElement,document.body].forEach(e=>{const o=new MutationObserver(later);o.observe(e,{attributes:true});watch.push(o)});
// The buttons get a row of their own if they would cover a part of the picture.
const bar=()=>{root.classList.remove("gppl-bar");const t=root.querySelector(".gppl-tools").getBoundingClientRect();if(!t.width)return;const hit=(l,o,r,b)=>r>t.left-6&&l<t.right+6&&b>t.top-6&&o<t.bottom+6;
const covered=e=>{if(!e.dataset.from){const r=e.getBoundingClientRect();return hit(r.left,r.top,r.right,r.bottom)}const m=e.getScreenCTM(),n=e.getTotalLength();for(let i=0;i<=60;i++){const p=e.getPointAtLength(n*i/60).matrixTransform(m);if(hit(p.x,p.y,p.x,p.y))return true}return false};
if([...svg.querySelectorAll("g[data-node],text,path[data-from]")].some(covered))root.classList.add("gppl-bar")};
bar();addEventListener("load",bar,{signal:page.signal});
// A picture that is much larger than its window starts at the top in a size that a person can read. "Fit" shows all of it.
const width=root.clientWidth,scale=0.7;if(width&&Math.min(width/home.w,height/home.h)<0.45){v={w:width/scale,h:height/scale,x:0,y:home.y};v.x=home.w<v.w?home.x+(home.w-v.w)/2:home.x;draw()}
const point=(x,y)=>{const m=svg.getScreenCTM().inverse();return{x:x*m.a+m.e,y:y*m.d+m.f}};
const zoom=(k,p)=>{const w=Math.min(home.w*4,Math.max(Math.min(home.w/20,(root.clientWidth||home.w)/3),v.w*k));k=w/v.w;v={x:p.x-(p.x-v.x)*k,y:p.y-(p.y-v.y)*k,w:w,h:v.h*k};draw()};
const center=()=>({x:v.x+v.w/2,y:v.y+v.h/2});
// The saved file is always the complete picture, without the zoom and the highlight of the window
const save=()=>{const s=svg.cloneNode(true);s.setAttribute("viewBox",[home.x,home.y,home.w,home.h].join(" "));s.setAttribute("width",home.w);s.setAttribute("height",home.h);
s.style.background="#fff";s.querySelectorAll(".gppl-on").forEach(e=>e.classList.remove("gppl-on"));
const url=URL.createObjectURL(new Blob([new XMLSerializer().serializeToString(s)],{type:"image/svg+xml"}));
const a=document.createElement("a");a.href=url;a.download="model.svg";document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),1000)};
const act={in:()=>zoom(1/1.3,center()),out:()=>zoom(1.3,center()),fit:()=>{v={...home};draw()},save:save,split:split};
root.querySelectorAll("button").forEach(e=>e.addEventListener("click",()=>act[e.dataset.act]()));
svg.addEventListener("wheel",e=>{if(!(e.ctrlKey||e.metaKey))return;e.preventDefault();zoom(Math.exp(Math.max(-60,Math.min(60,e.deltaY))*0.01),point(e.clientX,e.clientY))},{passive:false});
svg.addEventListener("dblclick",e=>{e.preventDefault();zoom(e.shiftKey?1.6:1/1.6,point(e.clientX,e.clientY))});
const fingers=new Map();let dragged=false;
svg.addEventListener("pointerdown",e=>{if(e.button!==0)return;fingers.set(e.pointerId,{x:e.clientX,y:e.clientY});svg.setPointerCapture(e.pointerId);dragged=true;root.classList.add("gppl-drag")});
svg.addEventListener("pointermove",e=>{const last=fingers.get(e.pointerId);if(!last)return;const now={x:e.clientX,y:e.clientY};
if(fingers.size===1){const s=svg.getScreenCTM().a;v.x-=(now.x-last.x)/s;v.y-=(now.y-last.y)/s;draw()}
else{const other=[...fingers].find(([id])=>id!==e.pointerId)[1],far=p=>Math.hypot(p.x-other.x,p.y-other.y);if(far(now)>0)zoom(far(last)/far(now),point((now.x+other.x)/2,(now.y+other.y)/2))}
fingers.set(e.pointerId,now)});
const stop=e=>{fingers.delete(e.pointerId);if(!fingers.size){dragged=false;root.classList.remove("gppl-drag")}};svg.addEventListener("pointerup",stop);svg.addEventListener("pointercancel",stop);
const move=(x,y)=>()=>{v.x+=x*v.w/10;v.y+=y*v.h/10;draw()};
const keys={ArrowLeft:move(-1,0),ArrowRight:move(1,0),ArrowUp:move(0,-1),ArrowDown:move(0,1),"+":act.in,"=":act.in,"-":act.out,"0":act.fit};
svg.addEventListener("keydown",e=>{if(e.ctrlKey||e.metaKey||e.altKey||!keys[e.key])return;e.preventDefault();e.stopPropagation();keys[e.key]()});
// The text of a mark, also for a keyboard and a touch screen
const note=document.createElement("div");note.className="gppl-note";note.setAttribute("role","status");root.appendChild(note);
const tell=text=>{note.textContent=text;note.classList.toggle("gppl-on",!!text)};
svg.querySelectorAll("[data-mark]").forEach(m=>{const text=m.querySelector("title").textContent;m.setAttribute("tabindex","0");m.setAttribute("role","note");m.setAttribute("aria-label",text);
m.addEventListener("focus",()=>tell(text));m.addEventListener("blur",()=>tell(""));m.addEventListener("pointerup",()=>tell(text))});
const nodes=svg.querySelectorAll("[data-node]"),edges=svg.querySelectorAll("[data-from]");
nodes.forEach(n=>{const i=n.dataset.node;
n.addEventListener("mouseenter",()=>{if(dragged)return;const on=new Set([i]);edges.forEach(e=>{const t=e.dataset.from===i||e.dataset.to===i;e.classList.toggle("gppl-on",t);if(t){on.add(e.dataset.from);on.add(e.dataset.to)}});nodes.forEach(m=>m.classList.toggle("gppl-on",on.has(m.dataset.node)));root.classList.add("gppl-focus")});
n.addEventListener("mouseleave",()=>root.classList.remove("gppl-focus"))});
})();
"""

# The page gets the script without its comments
const HTML_VIEW_CODE = replace(HTML_VIEW_SCRIPT, r"^// .*\n"m => "")

function Base.show(io::IO, ::MIME"text/html", view::ModelView)
    id = string("gppl-view-", Threads.atomic_add!(HTML_VIEW_COUNTER, 1), "-", string(hash(view.nodes), base = 16))
    print(io, "<div class=\"gppl-view\" id=\"", id, "\"><style>", HTML_VIEW_STYLE, "</style>")
    print(io, "<img alt=\"The structure of the model\" src=\"data:image/svg+xml;base64,", Base64.base64encode(show, MIME"image/svg+xml"(), view), "\">")
    return print(io, "<script>", replace(HTML_VIEW_CODE, "ID" => id), "</script></div>")
end
