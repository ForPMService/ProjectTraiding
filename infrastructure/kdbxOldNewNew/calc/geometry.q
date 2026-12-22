/ Параметры прямой по последним пяти подтверждённым точкам одного типа.
.geo.line:{[x;y]
  if[5>count x;:3#0n];
  u:"f"$-5#x;
  v:y -5#x;
  b:cov[u;v]%var u;
  (b;(avg v)-b*avg u;first u)
  };
.geo.at:{[line;j] line[1]+j*line 0};
.geo.share:{[p]
  if[6>count p;:0n];
  x:-6#p;
  avg (1 _ x)>-1 _ x
  };
.geo.triplet:{[x;xp;y;yp;j;c;direction]
  / Вершины x и две впадины между ними. Для обратной фигуры цены меняют знак.
  v:4#0n;
  if[count[x]<2;:v];
  pts:direction*xp x;
  v[0]:abs (last pts)-last -1 _ pts;
  if[count[x]<3;:v];
  a:-3#pts;
  v[1]:a[1]-a[0]|a[2];
  v[2]:abs a[0]-a[2];
  z:y where (y>first -3#x)&y<last x;
  if[count[z]=2;
    neck:yp[first z]+(j-first z)*(yp[last z]-yp[first z])%(last z)-first z;
    v[3]:direction*c-neck];
  v
  };
.geo.row:{[points;h;l;c;a;j]
  v:18#0n;
  if[0=count points;:v];
  hi:points[`idx]where points[`top];
  lo:points[`idx]where not points[`top];
  v[0]:.geo.share h hi;
  v[1]:.geo.share l lo;
  u:.geo.line[hi;h];d:.geo.line[lo;l];
  width:.geo.at[u;j]-.geo.at[d;j];
  anchor:u[2]|d[2];
  w:.geo.at[u;anchor]-.geo.at[d;anchor];
  if[(width>0)&w>0;v[4]:width%w];
  v[7]:"f"$j-last points`idx;
  p:points`price;
  if[count[p]>1;
    amp:abs (last p)-last -1 _ p;
    if[amp>0;v[5]:(0f|($[last points`top;1f;-1f])*(last p)-c)%amp];
    if[count[p]>2;
      old:abs (last -1 _ p)-last -2 _ p;
      if[old>0;v[6]:amp%old]]];
  if[a>0;
    v[2 3]:(u[0],d[0])%a;
    v[8]:(.geo.at[u;j]-c)%a;
    v[9]:(c-.geo.at[d;j])%a;
    v[10 12 14 16]:.geo.triplet[hi;h;lo;l;j;c;1f]%a;
    v[11 13 15 17]:.geo.triplet[lo;l;hi;h;j;c;-1f]%1 1 1 -1f*a];
  v
  };
