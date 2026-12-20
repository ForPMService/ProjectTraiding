/ Синхронный двоичный запрос qIPC — символ команды или список (команда;аргументы...).
/ Маршруты привязаны к функциям напрямую. Присланный текст не исполняется.
.wire.names:`status`schema`input`read`profile`calendar`begin`finish`put`page`erase`rebuild`graphs`recalculate`stamp;
.wire.argc:.wire.names!0 0 1 5 4 3 0 0 3 3 4 0 1 1 1;
.wire.calls:.wire.names!(.api.status;.api.schema;.api.input;.api.read;.api.profile;.api.calendar;.api.begin;.api.finish;.api.put;.api.page;.api.erase;.api.rebuild;.api.graphs;.api.recalculate;.api.stamp);
.wire.receive:{[msg]
  req:$[-11h=type msg;enlist msg;msg];
  .sch.must[(type req) in 0 11h;"binary command expected"];
  .sch.must[0<count req;"empty command"];
  verb:first req;
  .sch.must[-11h=type verb;"command must be a symbol"];
  .sch.must[verb in .wire.names;"unknown command"];
  .sch.must[(count req)=1+.wire.argc verb;"command arity"];
  f:.wire.calls verb;
  if[1=count req;:f[]];
  f . 1 _ req
  };
.z.pg:.wire.receive;
.z.ps:{[msg] '"use synchronous IPC"};
.z.ph:{[msg] '"HTTP disabled"};
.z.pp:{[msg] '"HTTP disabled"};
