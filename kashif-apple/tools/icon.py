import cairocffi as c, math
S=1024; s=c.ImageSurface(c.FORMAT_RGB24,S,S); x=c.Context(s)
rgb=lambda h:[int(h[i:i+2],16)/255 for i in(0,2,4)]
for i,(h,y) in enumerate([('F5C400',0),('B9A032',430),('5E6B55',640),('232C27',820)]): x.set_source_rgb(*rgb(h)); x.rectangle(0,y,S,S-y); x.fill()
x.set_source_rgb(*rgb('1D2420')); x.set_line_width(58); x.set_line_cap(1); x.set_line_join(1)
# خط نبض ينزل في العمق
for i,(a,b) in enumerate([(130,250),(380,250),(500,860),(640,150),(730,250),(894,250)]): (x.move_to if i==0 else x.line_to)(a,b)
x.set_source_rgb(1,1,1); x.set_line_width(96); x.stroke_preserve(); x.set_source_rgb(*rgb('1D2420')); x.set_line_width(52); x.stroke()
s.write_to_png('Resources/Assets.xcassets/AppIcon.appiconset/icon.png')
