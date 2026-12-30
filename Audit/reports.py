from recompute import *
from PIL import Image,ImageDraw,ImageFont
from reportlab.pdfgen.canvas import Canvas
from reportlab.pdfbase import pdfmetrics as fm
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.colors import HexColor
from reportlab.lib.pagesizes import A4
from reportlab.lib.utils import simpleSplit
from docx import Document
from docx.shared import Pt,RGBColor
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.enum.table import WD_TABLE_ALIGNMENT
from io import BytesIO
import os,json,hashlib
fonts=Path(os.environ.get('DPC_FONTS','C:/Windows/Fonts'))
for nm,f in [('C','calibri'),('B','calibrib'),('M','consola')]:fm.registerFont(TTFont(nm,str(fonts/(f+'.ttf'))))
NAV='15344C';INK='1D3746';T='006E6B';O='B14327';M='526979';ICE='EDF4F6';WHITE='FFFFFF';colors=[T,O,'415CCA','8D4C95']
def chart(lines,unit,xlab='Model time (ms)',h=155):
 w,H=1900,int(1900*h/498);im=Image.new('RGB',(w,H),'white');d=ImageDraw.Draw(im)
 f=ImageFont.truetype(str(fonts/'calibri.ttf'),34);b=ImageFont.truetype(str(fonts/'calibrib.ttf'),35)
 l,r,t,bt=175,w-64,81,H-102
 lo=min(min(x) for x,y,z in lines);hi=max(max(x) for x,y,z in lines);a=min(min(y) for x,y,z in lines);c=max(max(y) for x,y,z in lines)
 span=(c-a) or max(abs(c),1)*.1;a-=span*.09;c+=span*.09
 if unit=='Max |J| (µs)':a=0;c=1200
 X=lambda v:int(l+(v-lo)*(r-l)/(hi-lo));Y=lambda v:int(bt-(v-a)*(bt-t)/(c-a))
 d.text((10,6),unit,font=b,fill='#'+NAV)
 for v in np.linspace(a,c,5):
  k=Y(v);d.line((l,k,r,k),'#D5E2E6',3);d.text((l-18,k),f'{v:.4g}',anchor='rm',font=f,fill='#'+M)
 for v in (np.array([1,12,24,36,48,60]) if xlab=='Block index' else np.linspace(lo,hi,6)):
  k=X(v);d.line((k,t,k,bt),'#E3EBEE',2);d.text((k,bt+12),f'{v:.4g}',anchor='mt',font=f,fill='#'+M)
 d.text(((r+l)//2,H-7),xlab,anchor='mb',font=b,fill='#'+NAV);d.line((l,t,l,bt,r,bt),'#78909C',3)
 if a<0<c:d.line((l,Y(0),r,Y(0)),'#9EB4BC',3)
 pos=r
 for i in reversed(range(len(lines))):
  x,y,label=lines[i];color='#'+colors[i];d.text((pos,8),label,font=b,fill=color,anchor='rt')
  pos-=d.textlength(label,font=b)+25;d.line((pos-55,26,pos,26),color,7);pos-=112
  pts=[(X(xx),Y(yy)) for xx,yy in zip(x,y)];d.line(pts,fill=color,width=5,joint='curve')
  if len(pts)<90:
   for q,v in pts:d.ellipse((q-7,v-7,q+7,v+7),fill=color)
 buf=BytesIO();im.save(buf,format='PNG');return buf.getvalue()
def fmt(p,s,z=10,b=False,col=INK,line=None,after=0,mono=False):
 p.paragraph_format.space_before=Pt(0);p.paragraph_format.space_after=Pt(after);p.paragraph_format.line_spacing=Pt(line or z*1.25)
 r=p.add_run(str(s));r.bold=b;r.font.name='Consolas' if mono else 'Calibri';r.font.size=Pt(z);r.font.color.rgb=RGBColor.from_string(col)
 return r
def el(t,**kw):
 x=OxmlElement('w:'+t)
 for k,v in kw.items():x.set(qn('w:'+k),str(v))
 return x
width,height=A4
class Doc:
 def __init__(self,path,code,title):
  self.path=path;path.parent.mkdir(parents=True,exist_ok=True);self.code=code;self.title=title
  self.pdf=Canvas(str(path.with_suffix('.pdf')),pagesize=A4,invariant=1);self.pdf.setTitle(title);self.pdf.setAuthor('Farhood Jahanian and Alborz Seifaei');self.num=0
  self.w=Document();self.w.core_properties.title=title;self.w.core_properties.author='Farhood Jahanian and Alborz Seifaei'
  s=self.w.sections[0];s.page_width=Pt(width);s.page_height=Pt(height);s.top_margin=Pt(55);s.bottom_margin=Pt(49);s.left_margin=s.right_margin=Pt(49);s.header_distance=Pt(25);s.footer_distance=Pt(23)
  fmt(s.header.paragraphs[0],'FARHOOD    /    DPC       •       DESKTOP REAL-TIME SIMULATION                                      '+code,9,True,T)
  ft=s.footer.paragraphs[0];fmt(ft,'RESEARCH RECORD     /     '+code+'                                     MODEL & TIMING EVIDENCE                  ',8,True,M)
  ft._p.append(el('fldSimple',instr='PAGE'))
 def txt(self,x,y,s,z,col=INK,f='C',right=False):
  p=self.pdf;p.setFillColor(HexColor('#'+col));p.setFont(f,z);(p.drawRightString if right else p.drawString)(x,height-y,str(s))
 def rect(self,x,y,w,h,col):
  self.pdf.setFillColor(HexColor('#'+col));self.pdf.rect(x,height-y-h,w,h,fill=1,stroke=0)
 def end(self):
  if self.y>764:print('HEIGHT',self.code,self.num,round(self.y))
  self.txt(49,811,'DESKTOP SIMULATION     /     '+self.code,8,M,'B');self.txt(546,811,'%02d'%self.num,9,T,'B',True);self.pdf.showPage()
 def page(self,sec,title):
  if self.num:self.end()
  self.num+=1;self.rect(49,40,497,1,'CBDDE1');self.rect(49,40,70,2,T);self.txt(49,30,'FARHOOD    /    DPC',10,NAV,'B');self.txt(546,30,self.code,9,T,'B',True)
  self.y=57
  p=self.w.add_paragraph();p.paragraph_format.page_break_before=self.num>1
  fmt(p,sec.upper(),9,True,T,12,4);self.txt(49,self.y+9,sec.upper(),9,T,'B');self.y+=16
  z=min(23,490/fm.stringWidth(title,'B',1));self.txt(49,self.y+z,title,z,NAV,'B');self.y+=34
  p=self.w.add_paragraph(style='Heading 1');fmt(p,title,z,True,NAV,28,6)
 def p(self,s,z=10.6,col=INK,b=False):
  ln=z*1.3
  for l in simpleSplit(s,'B' if b else 'C',z,493):
   self.txt(49,self.y+z,l,z,col,'B' if b else 'C');self.y+=ln
  self.y+=7;fmt(self.w.add_paragraph(),s,z,b,col,ln,7)
 def h(self,s):
  self.y+=4;self.txt(49,self.y+12,s,13,NAV,'B');self.y+=21
  p=self.w.add_paragraph(style='Heading 2');fmt(p,s,13,True,NAV,17,4);p.paragraph_format.space_before=Pt(4)
 def note(self,s):self.p(s,9.5,M)
 def box(self,s,mono=False):
  z=9.2 if mono else 10.1;ft='M' if mono else 'B';lines=[]
  for a in s.split('\n'):lines.extend(simpleSplit(a,ft,z,475))
  for l in lines:
   if fm.stringWidth(l,ft,z)>477:print('WIDE',l)
  self.rect(49,self.y,497,len(lines)*13+12,ICE);self.rect(49,self.y,2,len(lines)*13+12,T)
  self.y+=6
  for a in lines:self.txt(59,self.y+10,a,z,T,ft);self.y+=13
  self.y+=13;p=self.w.add_paragraph();p._p.get_or_add_pPr().append(el('shd',fill=ICE));p.paragraph_format.left_indent=Pt(6)
  fmt(p,'\n'.join(lines),z,not mono,T,14,9,mono)
 def codeblock(self,s):self.box(s,True)
 def tab(self,head,rows,weights=None,z=9.3):
  vals=[[str(a) for a in row] for row in [head]+list(rows)];n=len(head)
  if not weights:weights=[max(fm.stringWidth(v[j],'B',z) for v in vals)+20 for j in range(n)]
  ws=np.array(weights)/sum(weights)*497
  table=self.w.add_table(rows=0,cols=n);table.autofit=False;table.alignment=WD_TABLE_ALIGNMENT.CENTER
  mar=el('tblCellMar')
  for side,v in zip(['top','bottom','left','right'],[45,45,87,87]):mar.append(el(side,w=v,type='dxa'))
  table._tbl.tblPr.append(mar)
  for j,w in enumerate(ws):table.columns[j].width=Pt(w)
  for i,v in enumerate(vals):
   assert len(v)==n;tr=table.add_row();cells=tr.cells
   bg=NAV if not i else (ICE if i%2 else 'F8FAFB');color=WHITE if not i else INK
   fs=[min(z,(w-11)/max(1,fm.stringWidth(a,'B',1))) if ' ' not in a else z for a,w in zip(v,ws)]
   lines=[simpleSplit(a,'B' if not i or j==0 else 'C',fs[j],ws[j]-11) for j,a in enumerate(v)]
   ht=max(map(len,lines))*12+6;self.rect(49,self.y,497,ht,bg);x=49
   for j,(a,w) in enumerate(zip(v,ws)):
    if fs[j]<7:print('SMALL',a)
    for k,l in enumerate(lines[j]):
     if fm.stringWidth(l,'B' if not i or j==0 else 'C',fs[j])>w-7:print('CELL',l)
     self.txt(x+5,self.y+12+k*12,l,fs[j],color,'B' if not i or j==0 else 'C')
    x+=w;cell=cells[j];cell.width=Pt(w);cell._tc.get_or_add_tcPr().append(el('shd',fill=bg))
    fmt(cell.paragraphs[0],a,fs[j],not i or j==0,color,12)
   self.y+=ht
  self.y+=8;fmt(self.w.add_paragraph(),'',2,line=6)
 def graph(self,lines,unit,cap,h=155,xlab='Model time (ms)'):
  from reportlab.lib.utils import ImageReader
  b=chart(lines,unit,xlab,h);self.pdf.drawImage(ImageReader(BytesIO(b)),49,height-self.y-h,497,h);self.y+=h+4
  p=self.w.add_paragraph();p.paragraph_format.line_spacing=1.0;p.paragraph_format.space_after=Pt(2);p.add_run().add_picture(BytesIO(b),width=Pt(496),height=Pt(h))
  self.note(cap)
 def save(self):
  self.end();self.pdf.save();self.w.save(self.path.with_suffix('.docx'))

titles=['Van der Pol startup check','Sine wave at 100 µs','Sine wave at 50 µs','RC charging','RL current rise','Series RLC transient','Synchronous buck converter','Boost converter','Inverting buck–boost converter','Single-phase bipolar inverter','Three-phase inverter','Instantaneous and fundamental power','Predictive direct power control','One-step delay compensation']
purpose=['','Check the signal path with a known waveform. Determine whether the two timed captures reproduce the offline trajectory.','Test whether halving the requested period doubles the observed rate. Treat waveform accuracy and clock behavior as separate questions.','Measure the discretization error during a first-order charging transient. The capacitor limits the initial voltage rise.','Check whether inductive current builds at the expected rate. Resistance sets both the DC value and the damping of the transient.','Resolve ringing and overshoot under light damping. Separate grid sampling of the peak from integration error at that sample.','Test whether the switched inductor and capacitor model reaches the expected step-down ratio and resolves the residual ripple.','Quantify the rise above the input voltage as the inductor releases stored energy into the output during the off interval.','Verify reversal of polarity and compare finite-ripple operation with the ideal continuous-conduction conversion ratio.','Check the polarity of a bipolar bridge and the attenuation of switching harmonics by an inductive load.','Test the floating neutral constraint and determine how the sampled switching pattern affects phase symmetry.','Separate instantaneous three-phase power, its continuous-time average and the contribution of the 50 Hz fundamental.','Evaluate one-step finite-control-set direct power control (FCS-DPC) with a simulated grid and converter in the same model.','Determine how a pending switch command changes power tracking and how much two-step prediction recovers.']
eq=['','y(t) = sin(2πft)     •     t[k] = kT     •     f = 50 Hz','y(t) = sin(2πft)     •     t[k] = kT     •     f = 50 Hz','RC dv/dt = 1 − v     •     v(t) = 1 − exp(−t/RC)','L di/dt = 1 − Ri     •     i(t) = (1 − exp(−Rt/L))/R','LC v″ + RC v′ + v = 1     •     α = R/(2L)     •     ωd = √(1/(LC) − α²)\nv(t) = 1 − exp(−αt) [cos(ωd t) + (α/ωd) sin(ωd t)]','L di/dt = g Vin − v     •     C dv/dt = i − v/R     •     Vdc ≈ D Vin','L di/dt = Vin − (1 − g)v     •     C dv/dt = (1 − g)i − v/R     •     Vdc ≈ Vin/(1 − D)','L di/dt = g Vin + (1 − g)v     •     C dv/dt = −(1 − g)i − v/R     •     Vdc ≈ −D Vin/(1 − D)','vAB = ±Vdc     •     L di/dt = vAB − Ri     •     i[k+1] = a i[k] + (1 − a)vAB[k]/R','vxN = Vdc (Sx − mean(Sa,Sb,Sc))     •     vab = vaN − vbN     •     L dix/dt = vxN − Rix','p = va ia + vb ib + vc ic     •     q = [(vb − vc)ia + (vc − va)ib + (va − vb)ic] / √3\nS1 = Σ V1 I1*     •     RMS phasors at 50 Hz, summed over phases']
eq+=['i[k+1] = a i[k] + (1 − a)u[k]/R − h v[k]     •     p + jq = 1.5 v conj(i)\na = exp(−RT/L)     •     h = (exp(jωT) − a)/(R + jωL)     •     J = (p* − p̂)² + (q* − q̂)²']*2
# Use plain prediction symbols for consistent text extraction.
eq=[x.replace('p̂','p_pred').replace('q̂','q_pred') for x in eq]
def params(n):
 if n<3:return [('Input','Unit amplitude, zero bias and initial phase, 50 Hz'),('Observation','Five cycles over 100 ms. No physical transducer.')]
 if n<=5:return [('Step / initial state','1 V at t = 0, zero stored energy'),('Network',['R = 1 kΩ, C = 1 µF, RC = 1 ms','R = 10 Ω, L = 10 mH, L/R = 1 ms','R = 10 Ω, L = 10 mH, C = 10 µF, α = 500 per second'][n-3])]
 if n<9:return [('Source / network',f'12 V DC, L = 20 mH, C = 220 µF, R = {5 if n==6 else 20} Ω, zero initial states'),('Gate g','500 Hz PWM, duty D = 0.5. Ten on steps followed by ten off steps.')]
 if n<=11:return [('Bridge / load','12 V DC, 10 Ω and 20 mH '+('in series' if n==9 else 'per phase, floating star neutral')),('Modulation','Sinusoidal PWM, m = 0.8, 50 Hz, 500 Hz carrier, 20 samples per carrier cycle')]
 return [('Grid / bridge','3 V phase RMS at 50 Hz, 12 V DC, 10 Ω and 20 mH per phase'),('Commands','p* rises from 0.5 to 1 W at 30 ms. q* rises from 0 to 0.3 var at 60 ms.')]
def theory(n):
 if n<=2:return 'The ideal waveform is evaluated at nominal model times. The recorded kernel timestamps form a second time axis. A signal can agree with the first axis even when its playback on the second axis is too slow.'
 if n<=5:return 'The discrete model advances the state by fourth-order Runge–Kutta (RK4). The comparison evaluates the continuous solution at exactly the saved model times. This isolates integration error from timestamp variations.'
 if n<=8:return 'The numerical model advances each fixed gate state with RK4. The independent reference integrates the corresponding linear state equation with a matrix exponential. Its switch edges lie on the same grid. The DC formula assumes a small ripple and ideal components.'
 if n<=11:return 'Compare RK4 current with the exact held-voltage update over each step, using a = exp(−RT/L). For the spectral comparison, project 400 samples from [60, 100) ms onto the 50 Hz complex exponential and scale by √2/N. This window contains two fundamental cycles.'
 return 'In the stationary complex αβ frame, u is converter voltage, v is grid voltage and i flows toward the grid. For each binary switch word, propagate the RL current and evaluate the squared power error. Positive p denotes export. '+('Apply the minimizing word immediately.' if n==12 else 'Instant applies the new word now. Delayed ignores a queued word. Comp predicts the queued step first, then scores the next step using the present reference. The queue starts at 000.')
def get(n,tag,case=''):return next(x for x in records if x[:3]==(n,tag,case))
def getr(n,tag,case=''):return get(n,tag,case)[3]
def runner(n):return next(dirs[n].glob('*.m')).stem
def fmtrow(r,ks,z=4):return [f'{r[k]:.{z}f}' for k in ks.split()]
def ex(v):return f'{v:.3e}'
def title(n):return titles[n]+(' at 100 µs' if 3<=n<=5 else '')
def rep(d,id,t):return Doc(d/'Report'/('Experiment_'+id),'TEST '+id,t)
def intro(doc,n,d,special=False):
 T=50 if n==2 or special else 100
 doc.page('01    /    Model and method',titles[n]+' at 50 µs' if special else title(n))
 doc.p(purpose[n]);doc.box(eq[n]);doc.p(theory(n))
 doc.h('Table 1   •   Experimental configuration')
 doc.tab(['Item','Setting'],params(n)+[('Grid',f'FixedStepDiscrete, T = {T} µs, stop at 0.1 s, {100000//T+1:,} points including both endpoints.'),('Platform','MATLAB R2024b and Simulink, Windows 11. '+('Offline files only.' if special else 'Desktop Real-Time 24.2 for timed runs.'))],[23,77])
 doc.h('Reproduction from a working copy')
 if special:
  mdl=next((d/'Study').glob('*.slx')).stem
  doc.p('In MATLAB, set Current Folder to Study inside this experiment. Run the exact archived offline model. Compare its yout structure with the simulink column of the paired CSV.')
  doc.codeblock(f"m = '{mdl}'; open_system(m);\ns = sim(m); y = s.get('yout');")
  doc.note('The separate Manual kit also contains a kernel model. Its presence does not establish that it was timed successfully.')
 elif n==2:
  doc.p('In the Data folder, inspect the original timestamped capture without starting a kernel trial. The checker reads saved values. For an offline waveform, change to Manual and run the second command separately.')
  doc.codeblock("Test02_Check50us('data',fullfile(pwd,'Test02_Jitter_RawData_01.mat'));\n% After changing to Manual\nDPC_Manual('offline');")
  doc.note('The RT and timestamp variants were separate captures. The 100 µs suite launcher does not include this test.')
 else:
  doc.p('Set Current Folder to the experiment folder named below. Use the first call for offline simulation. The commented calls are separate, optional live trials requiring a configured and idle kernel.')
  a=runner(n);doc.codeblock(f"% Experiments/{d.name}\n{a}('offline');\n% {a}('rt');\n% {a}('jitter');")
  doc.note('Keep templates with the runner. Use results for new captures and Data for preserved evidence. '+('The historical offline record ends at 10 ms. The current runner requests 100 ms.' if n==5 else 'Check the generated model and log lengths before comparing batches.'))
 if special:doc.note('Source   /   Study model and original offline CSV. B denotes the additional 50 µs study, not a second operator.')
 else:doc.note('Original report   /   Experiments/docs/reports/'+next((E/'docs/reports').glob(f'test-{n:02}*')).name+'   •   Farhood DPC')
def simple(doc,n,special=False):
 unit='amplitude' if n<3 else ('A' if n==4 else 'V')
 doc.page('02    /    Numerical results','Agreement on the model time grid')
 if special:
  r,c=studies[n,50];t=c['time_s'];y=c['simulink']
 else:
  _,_,_,r,t,y,_,_=get(n,'jitter-1' if n==5 else 'jitter')
 w=t<=({1:.1,2:.1,3:.006,4:.006,5:.012}[n]+1e-10)
 doc.graph([(t[w]*1000,y[w],'Saved output')],unit,'Figure 1. Simulated response on the nominal grid. The error trace below resolves differences too small to see on this scale.',137)
 doc.graph([(t[w]*1000,(y-ref(n,t))[w],'Output minus theory')],unit,'Figure 2. Pointwise residual against the analytical response. Subtraction near machine precision depends on evaluation order.',120)
 if special:
  p=studies[n,100][0]
  doc.tab(['Step','Points','RMSE','Peak |error|','At (ms)','Candidate gap'],[[str(T)+' µs',u['N'],ex(u['RMSE']),ex(u['MaxError']),f"{u['MaxAt_ms']:.2f}",ex(u['CandidateDiff'])] for T,u in [(100,p),(50,r)]])
  doc.p(f"Halving the step reduced the full-record RMSE by a factor of {p['RMSE']/r['RMSE']:.2f}. The last column is the largest absolute difference between the supplied candidate calculation and Simulink. All errors are in {unit}.")
 else:
  sel=[x[3] for x in records if x[0]==n and not x[1].startswith(('early','repeat')) and x[1] not in ['jitter-2','jitter-3','jitter-4']]
  doc.tab(['Capture','Points','RMSE to 10 ms','Full RMSE','Peak |error|'],[[a['Capture'],a['N']]+[ex(a[k]) for k in ('RMSE10','RMSE','MaxError')] for a in sel])
  doc.note(f'Table 2. Errors in {unit} over the available samples, including the endpoint. Full denotes the saved duration. '+('All three further stamped runs have the same simulated voltage.' if n==5 else 'Model outputs are simulated, including those from kernel runs.'))
 if n==1:doc.note('Over the first 1,000 points the RMS is 0.7071068 and the 50 Hz amplitude is 1.0000000. The source reports a mean of −1.275 × 10⁻¹⁵ and RMSE of 1.750 × 10⁻¹⁴. Re-evaluating the reference and mean changes the last digits at floating-point scale. All 1,000 primary intervals are within 5 µs of target.')
 if n==2:doc.note('Original RT mean and peak compute shares are 1.342% and 6.857% of the nominal period. With timestamps they are 1.235% and 5.862%. The RT numerical RMSE printed as 9.438 × 10⁻¹⁶ differs slightly under re-evaluation. These percentages exclude waiting and scheduling.')
 if n in [3,4]:doc.note('The early offline trial contains 101 points. The 1,001-point primary records have identical model outputs across modes.'+(' The additional RC repeat has the same RMSE.' if n==3 else ''))
 if n<=2:
  doc.p('The five cycles reproduce the prescribed waveform to floating-point precision. '+('At 200 samples per cycle, the three primary captures have equal signal values. The earlier capture uses a different time log and is kept separately.' if n==1 else 'The archived retest supplies the offline row. The original timed runs and the retest are separate records. Read the next page before interpreting the signal frequency.'))
 elif n<5:
  doc.p(f"At 1 ms the saved response is {y[np.argmin(abs(t-.001))]:.10f} {unit}, against {ref(n,.001):.10f} {unit}. At 10 ms it reaches {y[np.argmin(abs(t-.01))]:.10f} {unit}. The error is concentrated in the initial transient, so averaging over 100 ms reduces the reported RMSE.")
 else:
  doc.p(f"The sampled peak is {y.max():.8f} V at {1000*t[y.argmax()]:.3f} ms ({(y.max()-1)*100:.4f}% overshoot). The analytical peak is 1.60467907 V at 1.006115 ms. Its location falls between samples. Damped frequency is 496.96 Hz.")
 if special:
  doc.box('Conclusion   /   The smaller step improves numerical accuracy. Execution time, measured intervals, missed steps and jitter remain unknown. A nominal 20 kHz grid provides no evidence of 20 kHz wall-clock operation.')
def converter(doc,n):
 doc.page('02    /    Simulated converter','Switching ripple and conversion ratio')
 _,_,_,r,t,y,_,c=get(n,'offline');w=slice(800,1001)
 doc.graph([(1000*t,y[:,0],'Output')],'V','Figure 1. Startup and approach to periodic operation over the complete offline record.',146)
 doc.graph([(t[w]*1000,y[w,1],'Inductor current')],'A','Figure 2. Last ten switching cycles. Statistics exclude the endpoint to avoid counting the first sample of the next cycle.',126)
 doc.tab(['Signal','Mean','Exact mean','Minimum','P–P ripple','RMSE','Max error'],[[key]+fmtrow(r,' '.join(u+k for k in ['Mean','RefMean','Min','Ripple']),6)+[ex(r[u+k]) for k in ['RMSE','MaxErr']] for key,u in [('Output (V)','V'),('Inductor (A)','I')]])
 doc.note('Table 2. Means and sampled extrema use [80, 100) ms. RMSE and maximum absolute error compare all 1,001 points with the switched reference. Terminal ripple between grid points is not bounded by the sampled extrema.')
 ideal=[6,24,-12][n-6]
 doc.p(f"The mean differs from the ideal DC estimate of {ideal} V by {r['VMean']-ideal:+.6f} V. "+['The symmetric gate sequence gives the expected half-input output. The positive current minimum supports continuous conduction over the final window.','The switched solution explains the offset from the small-ripple estimate. The current does not reach zero in the final window.','The negative sign follows the chosen output polarity. A positive inductor current is consistent with delivery to a negative output.'][n-6])
 doc.p('All three modes use the same gate schedule. Offline versus timed peak differences are bounded by '+ex(max(getr(n,m)['OfflineDiff_Vout_V'] for m in ['rt','jitter']))+' V and '+ex(max(getr(n,m)['OfflineDiff_IL_A'] for m in ['rt','jitter']))+' A. Device losses, dead time and hardware switching delays were not measured.')

def inverter(doc,n):
 doc.page('02    /    Numerical results','Power definitions and averaging' if n==11 else 'RMS values and phase relationships')
 _,_,_,r,t,y,_,c=get(n,'offline');w=slice(600,1001);ms=t[w]*1000
 if n==11:
  doc.graph([(ms,c[k][w],l) for k,l in [('P_W','Instantaneous p'),('Pcycle_W','Cycle p')]],'W','Figure 1. Instantaneous active power and the supplied cycle statistic. Switching ripple persists even at constant load.',153)
  doc.tab(['Quantity','Start samples','Step integral','50 Hz only','Ripple RMS','Grid RMSE'],[[k]+fmtrow(r,' '.join(u+j for j in ('','time','1','ripple')),6)+[ex(r[u+'err'])] for k,u in [('p (W)','P'),('q (var)','Q')]])
  doc.note('Table 2. Means and ripple use [60, 100) ms. Grid RMSE uses all points against the provided exact switched-current reference. The step integral column is a time mean, obtained by averaging interval means.')
  doc.p(f"Within each step, the voltage stays fixed while current evolves exponentially. The sampled active-power average is {r['Ptime']-r['P']:.5f} W below the integrated value. Fundamental power omits the switching spectrum. The fundamental power factor is {r['PF']:.6f}.")
  doc.box(f"Direct abc reconstruction gives maximum differences of {ex(r['Pabc'])} W and {ex(r['Qabc'])} var. The sign of q follows the displayed phase order. Neither ripple RMS nor total power factor is the fundamental power factor.")
 else:
  doc.graph([(ms,c[k][w],l) for k,l in ([('Load_A','Load current')] if n==9 else [('Ia_A','A'),('Ib_A','B'),('Ic_A','C')])],'A','Figure 1. Offline simulated currents in the final two fundamental cycles.',148)
  if n==9:
   ix=slice(800,1001);doc.graph([(t[ix]*1000,c['Vab_V'][ix],'Bridge voltage')],'V','Figure 2. Sampled bridge levels over one cycle. Connecting lines do not model switch slew rate.',110)
  else:
   doc.graph([(ms,c['VaN_V'][w],'Phase A'),(ms,c['Vab_V'][w],'Line AB')],'V','Figure 2. The neutral floats, so phase voltage depends on all three gates.',115)
 pairs=[a for a in grid if a['ID']==n and a['Capture']=='offline']
 doc.tab(['Leg','Edges','V RMS','V at 50 Hz','I RMS','I at 50 Hz','Lag (°)']+(['Line RMS','Line 50 Hz'] if n>9 else []),[[a['Phase'],a['Transitions']]+fmtrow(a,'Vrms V50 Irms I50 Lag_deg'+(' LineRMS Line50' if n>9 else ''),5) for a in pairs],z=8.9)
 doc.note('Table '+('3' if n==11 else '2')+'. RMS quantities in V and A over [60, 100) ms. Edges count transitions across the full trace. '+('Line order is AB, BC, CA.' if n>9 else 'The voltage column refers to the full bridge.'))
 if n==10:doc.note('DC components for A, B and C are +40, −20 and −20 mV and approximately +4, −2 and −2 mA. The sampled bridge can generate small DC terms even though the sinusoidal references have none.')
 doc.p(f"Current RMSE is {ex(r['IRMSE'])} A with a peak absolute error of {ex(r['IMaxErr'])} A. "+(f"The voltage offset is {pairs[0]['Voffset']:.6f} V. Most current lies in the fundamental despite the wide switching spectrum of the voltage." if n==9 else f"Maximum |ia + ib + ic| is {ex(r['SumI'])} A. The 50 Hz negative-to-positive voltage ratio of {r['NegPct']:.4f}% indicates sampled modulation asymmetry despite a balanced load."))
def dpc(doc,n):
 doc.page('02    /    Closed-loop behavior','Tracking under a queued command' if n==13 else 'Power steps and tracking error')
 cases=['Instant','Delayed','Comp'] if n==13 else ['']
 x=get(n,'offline',cases[0]);t=x[4];y=x[5]
 for j in [0,1]:
  w=slice(270,381) if n==13 and j==0 else (slice(570,681) if n==13 else slice(None))
  lines=[(t[w]*1000,y[w,j+2],'Reference')]+[(t[w]*1000,get(n,'offline',k)[5][w,j],k or 'Simulated') for k in (cases[1:] if n==13 else cases)]
  doc.graph(lines,['W','var'][j],f"Figure {j+1}. "+['Active power around the 30 ms change.','Reactive power around the 60 ms change.'][j]+(' Zoom covers 11 ms.' if n==13 else ' Full simulation window.'),126)
 def tr(k,l,h):return next(r for r in tracks if r['ID']==n and r['Case']==k and r['Capture']=='offline' and r['Start_ms']==l and r['End_ms']==h)
 if n==12:
  doc.tab(['Window (ms)','p mean','q mean','p RMSE','q RMSE','p time','q time'],[[f'[{a}, {b})']+fmtrow(tr('',a,b),'Pmean Qmean Prmse Qrmse Ptime Qtime',5) for a,b in windows])
  doc.note('Table 2. Power in W and var. The last two columns average supplied within-step values. Tracking error uses the reference at each step start. Each interval excludes its right endpoint.')
  doc.p('Final-window q spans 0.16403 to 0.42830 var around 0.3 var. The short window after the active-power step has the largest active-power RMSE in this table. Choosing the minimum-cost vector controls the next sample but cannot force an arbitrary reference with a finite set of voltages.')
 else:
  doc.tab(['Window (ms)','Instant','Delayed','Comp'],[[f'[{a}, {b})']+[' / '.join(fmtrow(tr(k,a,b),'Prmse Qrmse')) for k in cases] for a,b in windows])
  doc.note('Table 2. Sampled tracking RMSE pairs, p in W and q in var. Offline trajectories, half-open windows. The controller does not use advance knowledge of a reference step.')
  doc.p('Compensation helps over the full record, although its q error in the first steady window need not be smaller than the instantaneous benchmark. The effect of a queued control action is distinct from scheduling variation.')
 doc.page('03    /    Controller verification','Prediction and switch selection')
 doc.tab(['Case','p mean','q mean','p time','q time','Peak I (A)','Changes'],[[k or 'Instant']+fmtrow(tr(k,80,100),'Pmean Qmean Ptime Qtime',5)+[f"{getr(n,'offline',k)['PeakI']:.5f}",getr(n,'offline',k)['Changes']] for k in cases])
 doc.note('Table 3. Final 20 ms power means in W and var. Peak absolute phase current and applied word transitions cover the entire record. A word change can switch more than one device.')
 if n==13:
  doc.h('Compensation relative to ignored delay')
  doc.tab(['Window','Reduction in p RMSE','Reduction in q RMSE'],[[f'[{a}, {b}) ms']+[f"{100*(1-tr('Comp',a,b)[key]/tr('Delayed',a,b)[key]):.2f}%" for key in ['Prmse','Qrmse']] for a,b in [(0,100),(80,100),(10,30),(40,60),(30,35),(60,65)]])
  doc.p('Reduction equals 100 × (1 − compensated RMSE / delayed RMSE). Compensation brings late tracking close to Instant. It cannot remove the first queued action after an unexpected step. A one-tick queue represents 100 µs of model time only.')
 else:
  doc.graph([(t[:201]*1000,y[:201,4],'Chosen binary word as an integer')],'Index','Figure 3. First fundamental cycle. A word is encoded as 4Sa + 2Sb + Sc. Lines show ordering only.',139)
  doc.p('The two zero vectors 000 and 111 produce the same converter voltage. A cost tie is admissible. Optimality here means the selected cost matches the smallest one-step cost among the eight candidates.')
 if n==12:doc.note('Across the first 1,000 applied states the RT leg transitions are A 336, B 338 and C 326. The audit reconstructs abc power and checks the supplied step means by 12-point Gaussian quadrature.')
 doc.h('Independent checks against the saved states')
 rr=[r for r in rows if int(r['ID'])==n]
 doc.tab(['Case','RT word gaps','Stamped gaps','Max Δp (W)','Max Δq (var)','Cost residual'],[[k or 'Instant']+[sum(np.any(get(n,m,k)[5][:,[4,11] if n==13 else [4]]!=get(n,'offline',k)[5][:,[4,11] if n==13 else [4]],axis=1)) for m in ['rt','jitter']]+[ex(max(r['OfflineDiff_'+u] for r in rr if r['Case']==k)) for u in ['P_W','q_var']]+[ex(max(r['CostGap'] for r in rr if r['Case']==k))] for k in cases])
 doc.note('Table 4. Word gaps count unequal rows versus offline. Δp and Δq are the largest absolute deviations across modes. The cost residual is the selected cost minus the minimum, in the unscaled numerical objective.')
 doc.p(f"The audit checks all {1001*len(rr):,} saved decisions and re-evaluates the RL update wherever a following sample exists. The largest complex current residual is {ex(max(r['PlantResidual'] for r in rr))} A. It also checks the grid phasor, power sign and the mapping from applied word to voltage.")
 doc.box('Scope   /   Both controller and plant were simulated. No separate controller, converter, ADC, PWM interface or round-trip communication link was tested.')
def timing(doc,n):
 rr=[x for x in records if x[0]==n and 'ExecMax' in x[3]];rr.sort(key=lambda x:('early' in x[1] or 'retest' in x[1], 'jitter' in x[1],{'Instant':1,'Delayed':2,'Comp':3}.get(x[2],0)))
 jt=[x for x in rr if x[6] is not None];r=jt[0][3]
 doc.page(('04' if n>=12 else '03')+'    /    Measured kernel logs','Timing evidence and interpretation')
 label=lambda x:x[1]+(' / '+x[2] if x[2] else '')
 doc.tab(['Capture','Steps','Mean','Minimum','P99','Peak','Above T'],[[label(x),x[3]['N']-1]+fmtrow(x[3],'ExecMean ExecMin ExecP99 ExecMax')+[x[3]['Over']] for x in rr])
 doc.note('Execution time in µs. The first execution entry is omitted because it represents no preceding step. P99 uses nearest rank. RT and jitter rows come from different trials.')
 doc.tab(['Stamped run','Mean Δt','Minimum','Maximum','RMS J','P99 |J|','Max |J|','|J| > 5'],[[label(x)]+fmtrow(x[3],'Mean Min Max RMS P99 Peak')+[x[3]['AbsGt5']] for x in jt],z=8.9)
 doc.note('Interval statistics in µs. J = Δt − requested period. The last column counts intervals. Only runs with timestamps support these metrics. Raw paths and full precision are in Audit/Captures.csv.')
 show=jt if n==13 else jt[:1]
 doc.graph([(x[4][1:]*1000,x[6],x[2] or label(x)) for x in show],'J (µs)','Interval error against nominal time at the end of each step. No trimming or interpolation of outliers.',110 if n==3 else 128)
 doc.p(f"The first stamped row spans {r['Span_s']*1000:.5f} ms over {r['Intervals']:,} intervals, equivalent to {r['Rate_Hz']:.3f} Hz on that clock. The largest absolute deviation in this row ends at {r['WorstEnd_ms']:.2f} ms of model time. "+('Earlier data are a separate session.' if n in [1,3,4] else ''))
 msg={1:'The newer waveform matches the model and the average pace is close to 10 kHz. The larger early spike remains relevant when sizing timing margins.',2:'The mean interval is nearly twice the request. The small compute cost cannot establish 20 kHz operation. Most nominal error is bias.',3:'The initial charging error is consistent with RK4. Late timestamp spikes occur after the electrical transient and cannot be inferred from voltage agreement.',4:'The RL model follows its analytical trajectory. Timing excursions remain visible despite identical nominal-grid currents.',5:'The first stamped run contains a 337.12 µs gap. None of the three repeats cancels that observation. Cause and missed interrupt count are unknown.',12:'The power controller is reproducible on this short grid. The longer records in 12L contain much larger excursions and compute times above budget.',13:'The modeled compensation benefit survives across numerical modes. The separate timing trials cannot establish a hardware latency or a deadline bound.'}.get(n,'The numerical checks support the simulated response. Measured execution stayed below the requested step in these short captures. Timestamp variation still limits the timing claim.')
 doc.box('Conclusion   /   '+msg+' No hard real-time guarantee follows.')

def t50(doc):
 r=getr(2,'jitter')
 doc.page('04    /    Clock investigation','Why the 20 kHz claim fails')
 doc.p(f"The model advances through five periods in 0.1 s. The timestamp span is {r['Span_s']:.9f} s, corresponding to {5/r['Span_s']:.5f} cycles per elapsed second if played at that pace. No analog waveform was measured.")
 doc.box(f"Nominal error RMS = {r['RMS']:.5f} µs     •     Mean bias = {r['Bias']:+.5f} µs     •     Sample SD = {r['SD']:.5f} µs")
 doc.p('Subtracting the measured mean describes scatter around the achieved pace. It hides the rate failure if used instead of the error against 50 µs. The separate retest shows the same approximate factor of two.')
 doc.h('Standalone timer measurements')
 vals=[]
 for u in sorted(set(r['Request'] for r in timers)):
  a=np.array([r['Observed'] for r in timers if r['Request']==u]);vals.append([int(u),len(a),f'{min(a):.5f}',f'{np.median(a):.5f}',f'{max(a):.5f}'])
 doc.tab(['Requested (µs)','Trials','Minimum (µs)','Median (µs)','Maximum (µs)'],vals)
 doc.note('Each observed value is elapsed time divided by tick count. The 24-trial sweep and 21-trial follow-up contribute 45 rows. TimerCheck adds three preliminary readings. Copies of the first sweep are counted once.')
 doc.p('The generated settings excerpt in Clock shows 5.0E-5 s. Readback follows the request while the observed period levels off near 100 µs below that setting. Timer averages and the stamped sine capture are consistent. The records do not isolate an operating-system, virtualization, driver or hardware cause.')
 doc.h('Unsuccessful attempts and duplicate labels')
 doc.p('Earlier logs report kernel access denied. One session records a base-only run (mean 0.91577 µs, peak 6.65111 µs, log only), then a missing make rule for the jitter object. A rate check rejects two 100 µs checks for incomplete or invalid time data. Path warnings alone provide no capture. Private logs are excluded.')
 doc.note('Some older reports label the 50 µs sine as Test 01. This edition assigns all 50 µs sine evidence to 02. An earlier successful build or an export marked VERIFIED cannot certify the clock rate.')
def longreport():
 doc=rep(E/'timing','12L','Extended controller timing')
 doc.page('01    /    Extended observation','Three 60-second controller runs')
 doc.p('The short predictive-control test establishes numerical behavior on a 100 ms grid. This extension asks whether the same nominal 100 µs cadence holds over longer observations. Only summary data were supplied.')
 doc.box(eq[12]);doc.p(theory(12))
 doc.tab(['Setting','Archived protocol'],params(12)+[('Grid','Fixed 100 µs, 600,000 intervals per trial, three separate runs'),('Signals','Timestamp and computation statistics only. No raw plant record in this subset.')],[23,77])
 doc.h('Operating procedure')
 doc.p('The timing folder contains run_stability.m and templates/T12_Base_RT_Jitter.slx. Use the same R2024b desktop build prerequisites as Test 12. The self-test checks synthetic metric calculations only. The following two commented commands would start new kernel work.')
 doc.codeblock("run_stability('selftest');\n% pilotFolder = run_stability(1,1,'pilot');\n% baselineFolder = run_stability(60,3,'baseline');")
 doc.p('START_HERE.m executes the sequence and requires the one-second pilot mean to differ from 100 µs by less than 1 µs. A successful pilot does not rule out later spikes. Compilation and pauses between runs are outside the measured spans.')
 doc.note('Provenance   /   Alborz HIL Lab, timing/runs.csv and seconds.csv. The protocol is documented by the supplied code. The original host identity, pilot record and operator are unverified. Keep these records separate from Farhood’s short captures.')
 doc.page('02    /    Timing results','Short computation and long gaps')
 doc.tab(['Run','Span (s)','Rate (Hz)','Mean (µs)','RMS J','P99 |J|','Max |J|'],[[i+1]+fmtrow(r,'Span_s Rate_Hz MeanPeriod_us RMS_us P99Abs_us MaxAbs_us',5) for i,r in enumerate(runs)])
 doc.note('Table 1. J is interval minus 100 µs. Jitter statistics in µs. Full-run percentiles are transcribed from runs.csv.')
 doc.tab(['Run','Mean CPU','Peak CPU','CPU > T','|J| > 5','Δt ≥ 2T','Δt ≥ 1 ms','Drift (ms)'],[[i+1]+fmtrow(r,'MeanCompute_us MaxCompute_us')+[int(r[k]) for k in ['OverBudget','AbsGt5','GapsGe2T','GapsGe1ms']]+[f"{r['Drift_us']/1000:.5f}"] for i,r in enumerate(runs)])
 doc.note('Table 2. CPU denotes the execution channel in µs, not host utilization. Counts may overlap. Drift is timestamp span minus nominal duration.')
 for i in range(3):
  v=seconds[seconds['Run']==i+1];doc.graph([(v['Second'],v['MaxAbs_us'],f'Run {i+1}')],'Max |J| (µs)','Figure '+str(i+1)+'. Maximum absolute interval error in each one-second block.',96,'Block index')
 doc.page('03    /    Aggregate validation','What the summary files support')
 doc.box('1,800,000 intervals     •     221 gaps at least 200 µs     •     42 gaps at least 1 ms     •     4 computations above 100 µs')
 doc.p('The largest absolute period error exceeds one millisecond in all three trials. The 42 millisecond-scale gaps form a subset of the 221 long gaps. A timestamp gap cannot be converted into a known number of dropped interrupts without a separate counter.')
 doc.h('Pooled checks from sixty blocks per run')
 doc.box('Mean interval = Σ span / Σ N     •     RMS = √[Σ (N × RMS²) / Σ N]\nCompute mean = Σ (N × block mean) / Σ N     •     Peak = maximum of block peaks')
 doc.tab(['Run','Blocks','Reported drift (µs)','Peak phase (µs)','P99.9 |J| (µs)'],[[i+1,60]+fmtrow(r,'Drift_us MaxPhaseError_us P999Abs_us') for i,r in enumerate(runs)])
 doc.p('Steps, spans, rate, mean interval, RMS jitter, mean and maximum execution, maximum absolute jitter and the counts available at both resolutions agree after aggregation. The full-run phase maximum, percentiles and 1 ms count cannot be reconstructed from the block summaries.')
 doc.h('Interpretation')
 doc.p('Run 2 finishes close to 60 seconds yet contains a gap above 1 ms. Its small final drift masks excursions during the run. Run 1 has the highest RMS jitter and the largest total drift. Without synchronized raw logs, it is impossible to pair the largest interval with the largest computation.')
 doc.p('No raw timing.mat, Raw.mat or electrical signals from these long runs were supplied. Control accuracy over 60 seconds is unresolved. The short-record RMSE cannot be transferred to this dataset.')
 doc.box('Conclusion   /   The long records rule out a claim that every observed computation fitted the budget. Typical throughput and worst observed performance must be reported separately.')
 doc.save()
def startup():
 d=E/'Test_00_Startup';doc=rep(d,'00',titles[0]);doc.page('Context    /    Screenshot evidence only','Van der Pol startup check')
 doc.p('The startup example checked that the Desktop Real-Time interface could open a model, reach its configured endpoint and display two states. Its evidence is a historical screen image and console description, without exported traces.')
 doc.box('dx1/dt = x2     •     dx2/dt = μ(1 − x1²)x2 − x1')
 doc.p('The nonlinear damping changes sign with the magnitude of the first state. The visible block diagram feeds the two states to a scope and routes a limited version to a second pane. A separate Real-Time Sync block feeds the Missed Ticks scope.')
 doc.tab(['Item','Observed or reported information'],[('Example','Real-Time Van der Pol Simulation, sldrtex_vdp, μ = 1 shown'),('Environment','MATLAB R2024b, Simulink Desktop Real-Time kernel 24.2.0'),('Settings','Run in Kernel selected, ode5 shown, stop time 10.0 s. A value of 0.1 was reported without the original query label.'),('Displayed result','Two bounded oscillating traces. End time 10 s. Missed Ticks appears flat at zero on the visible scale.'),('Unavailable','Raw data, original source copy, execution times, reliable sample interval, jitter and error against a reference.')],[25,75])
 doc.h('Historical procedure and failures')
 doc.p('A direct lookup of sldrtex_vdp initially failed. The example later opened in the R2024b example directory. In the Desktop Real-Time tab the operator chose Run in Kernel and Run in Real Time. A subsequent save attempt referenced an unloaded diagram called DPC_vdp_test. Its existence as a saved model is unverified.')
 doc.p('A warning concerned spaces in the installation path. The displayed scope reached the endpoint. No new startup run, model reconstruction or numerical reading of graph pixels was performed for this package.')
 doc.box('Conclusion   /   This is a startup observation only. The flat visible line does not verify a deadline guarantee. The example is outside the numbered benchmark suite and has no packaged launcher.')
 doc.save()
def experiments():
 startup()
 for n,d in sorted(dirs.items()):
  doc=rep(d,f'{n:02}',title(n));intro(doc,n,d)
  (simple if n<=5 else converter if n<=8 else inverter if n<=11 else dpc)(doc,n)
  timing(doc,n)
  if n==2:t50(doc)
  doc.save()
  if 3<=n<=5:
   dd=E/d.name.replace('100us','50us');doc=rep(dd,f'{n:02}B',titles[n]+' at 50 µs');intro(doc,n,dd,True);simple(doc,n,True);doc.save()
 longreport()
if __name__=='__main__':experiments()
