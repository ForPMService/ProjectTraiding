/ Раздельная проверка четырёхчасового и дневного рядов. Опоры вычисляет .swing.run.
/ Двенадцать свечей в цикле, максимум на смещении 3, минимум на смещении 9.
.probe.shapes:{[sc;grp]
  n:96;
  dt:"n"$60000000000*$[sc=`d1;1440;240];
  tm:2026.01.01D00:00:00.000000000+dt*til n;
  px:n#100 102 104 106 104 102 100 98 96 94 96 98e;
  t:([]begin:tm;high:px+1e;low:px-1e;close:px);
  c:([]begin:tm;stop:tm+dt);
  p:.swing.cover[.swing.run[sc;t];t;c];
  .sch.must[((3+12*til 8)~p`hi)&((9+12*til $[sc=`d1;7;8])~p`lo);"swing positions"];
  $[grp=`geometry;
    [z:.geo.run[sc;t;c;();p];
     .sch.must[0f=last z`resistance_slope_atr;"geometry resistance"]];
    [z:.patterns.run[sc;t;c;();p;()];
     .sch.must[any 2=z`rectangle_status;"rectangle not detected"]]];
  nm:.sch.byScale sc;
  cs:.sch.owned[nm;grp];
  .sch.must[(count[cs]=count key z)&all cs in key z;"shape columns"];
  .sch.must[all n=count each value z;"shape lengths"];
  types:.sch.defs[nm]`types;
  .sch.cast'[types cs;z cs];
  1b
  };
