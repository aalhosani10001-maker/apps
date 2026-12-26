/* رسم الجهاز بأجزائه الملونة حسب النتيجة، والأيقونات، والرسوم المباشرة */
const IC={scan:'<path d="M4 8V5a1 1 0 0 1 1-1h3M16 4h3a1 1 0 0 1 1 1v3M20 16v3a1 1 0 0 1-1 1h-3M8 20H5a1 1 0 0 1-1-1v-3M7 12h2l1.5-3 3 6 1.5-3h2"/>',live:'<path d="M3 12h4l3-8 4 16 3-8h4"/>',test:'<path d="M9 4h6M10 4v6l-5 8a1.5 1.5 0 0 0 1.3 2h11.4a1.5 1.5 0 0 0 1.3-2l-5-8V4M8 15h8"/>',hist:'<path d="M4 12a8 8 0 1 0 2.5-5.8L4 8.5M4 4v4.5h4.5M12 8v4.5l3 2"/>',
ok:'<path d="M5 13l4.5 4.5L19 7"/>',warn:'<path d="M12 4 2.8 19.5h18.4zM12 10v4.5M12 17v.2"/>',bad:'<path d="M6 6l12 12M18 6 6 18"/>',block:'<path d="M6 11h12v9H6zM8.5 11V8a3.5 3.5 0 0 1 7 0v3"/>',info:'<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 7.8v.2"/>',unk:'<circle cx="12" cy="12" r="9" stroke-dasharray="3 3"/>',down:'<path d="M6 9l6 6 6-6"/>',back:'<path d="M9 5l7 7-7 7"/>',phone:'<rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M11 18.5h2"/>',mac:'<path d="M5 16V6a1 1 0 0 1 1-1h12a1 1 0 0 1 1 1v10M2.5 19h19L19 16H5z"/>',share:'<path d="M12 15V4M8 7.5 12 4l4 3.5M6 12v7h12v-7"/>',del:'<path d="M4 7h16M9 7V4h6v3M6.5 7l1 13h9l1-13"/>',doc:'<path d="M6 3h8l4 4v14H6zM14 3v4h4M9 12h6M9 16h6"/>'};
const ic=(n,c)=>'<svg class="i '+(c||'')+'" viewBox="0 0 24 24" aria-hidden="true">'+IC[n]+'</svg>';
const MARK={ok:'✓',warn:'!',bad:'✕',block:'✕',unk:'؟',info:'i'};
function laptop(j){
  const st={};j.secs.forEach(s=>st[s.k]=s);const s=k=>st[k]?st[k].state:'unk';
  const P=(k,shape,x,y,label)=>'<g class="p '+s(k)+'" data-a="sec" data-v="'+k+'" role="button" aria-label="'+(st[k]?st[k].t+': '+st[k].line:'')+'">'+shape+(label?'<text x="'+x+'" y="'+y+'">'+label+' '+MARK[s(k)]+'</text>':'')+'</g>';
  const R=(x,y,w,h,r)=>'<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+(r||5)+'"/>';
  const lap=!!st.battery||!!st.input;let keys='';for(let r=0;r<4;r++)for(let c=0;c<11;c++)keys+='M'+(83+c*18)+' '+(181+r*13)+'h14v9h-14z';
  return '<svg class="lap" viewBox="0 0 360 412" role="img" aria-label="رسم الجهاز وحالة كل قطعة"><rect class="shell" x="44" y="4" width="272" height="156" rx="13"/>'+P('screen',R(54,24,252,127,4),180,92,'الشاشة')+P('camera',R(136,8,88,13,6))+'<rect class="shell" x="44" y="164" width="272" height="124" rx="13"/>'
  +P('sound',R(52,178,22,54)+R(286,178,22,54))+P('input','<path d="'+keys+'"/>'+R(124,240,112,42,6),180,266,'اللمس')
  +'<rect class="shell" x="44" y="296" width="272" height="112" rx="13"/>'+P('ports',R(38,312,11,14,3)+R(38,332,11,14,3)+R(311,312,11,14,3))+P('heat',R(56,304,82,42),97,330,'المعالج')+P('memory',R(144,304,72,42),180,330,'الذاكرة')+P('disk',R(222,304,82,42),263,330,'القرص')
  +(st.battery?P('battery',R(56,352,248,48,7),180,381,'البطارية'):'')+'</svg>'}
function phoneSvg(j,pad){
  const st={};j.secs.forEach(s=>st[s.k]=s);const s=k=>st[k]?st[k].state:'unk',R=(x,y,w,h,r)=>'<rect x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" rx="'+(r||5)+'"/>';
  const P=(k,shape,x,y,l)=>'<g class="p '+s(k)+'" data-a="sec" data-v="'+k+'" role="button" aria-label="'+(st[k]?st[k].t+': '+st[k].line:'')+'">'+shape+(l?'<text x="'+x+'" y="'+y+'">'+l+' '+MARK[s(k)]+'</text>':'')+'</g>',r=pad?16:26;
  return '<svg class="lap" viewBox="0 0 360 352" role="img" aria-label="رسم الجهاز وحالة كل قطعة"><rect class="shell" x="10" y="6" width="162" height="334" rx="'+r+'"/>'+P('screen',R(18,40,146,266,8),91,190,'الشاشة')+P('input',R(58,20,66,14,7))+P('sound',R(66,9,50,7,3)+R(26,318,44,12,4)+R(112,318,44,12,4))+P('ports',R(76,317,30,14,5))
  +'<rect class="shell" x="188" y="6" width="162" height="334" rx="'+r+'"/>'+P('camera',R(198,16,72,72,14),234,56,'الكاميرا')+P('wireless',R(276,16,64,32,7),308,37,'الشبكة')+P('sensors',R(276,54,64,34,7),308,76,'حساسات')+P('heat',R(198,96,142,38,7),269,120,'المعالج')+P('memory',R(198,140,68,38,7),232,164,'الذاكرة')+P('disk',R(272,140,68,38,7),306,164,'التخزين')+P('battery',R(198,184,142,146,12),269,261,'البطارية')+'</svg>'}
const devDraw=(R,j)=>!R.dev||R.dev==='mac'?laptop(j):R.dev==='phone'||R.dev==='pad'?phoneSvg(j,R.dev==='pad'):'';
function chart(series,min,max,h){ // series: [{d:[..],c:'--ln1'}]
  const W=600,H=h||130,N=120,y=v=>H-6-(Math.max(min,Math.min(max,v))-min)/(max-min)*(H-12);let g='';
  for(let i=0;i<=2;i++){const v=min+(max-min)*i/2;g+='<path d="M34 '+y(v)+'H'+W+'" stroke="var(--line)"/><text x="28" y="'+(y(v)+4)+'" text-anchor="end" font-size="13" fill="var(--mute)">'+Math.round(v)+'</text>'}
  series.forEach(s=>{const a=s.d.slice(-N);let p='';a.forEach((v,i)=>{if(v!=null)p+=(p?'L':'M')+(W-(a.length-1-i)*((W-40)/(N-1))).toFixed(1)+' '+y(v).toFixed(1)});g+='<path d="'+p+'" fill="none" stroke="var('+s.c+')" stroke-width="2.6" stroke-linejoin="round"/>'});
  return '<svg class="chart" viewBox="0 0 '+W+' '+H+'" preserveAspectRatio="none" style="height:'+H+'px">'+g+'</svg>'}
