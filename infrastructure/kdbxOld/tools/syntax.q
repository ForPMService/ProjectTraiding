/ Разбираем выражения в исходниках средствами запущенного q без выполнения.
/ Как в файлах q, отступ продолжает выражение. Команды загрузки проверяются при запуске.
.scan.errors:0;
.scan.total:0;
.scan.fail:{[file;ln;msg]
  -1 "KDBX_SOURCE ",file,":",(string ln)," ",msg;
  .scan.errors::1+.scan.errors;
  0b
  };
.scan.read:{[file]
  lines:read0 hsym `$file;
  lead:first each lines;
  starts:where not lead in " \t";
  ix:starts,count lines;
  j:0;
  do[count starts;
    i:ix j;
    j+:1;
    if[not (lead i) in "/\\";
      block:(i;(ix j)-i) sublist lines;
      block:block where "/"<>first each ltrim each block;
      @[parse;" " sv block;.scan.fail[file;i+1;]];
      .scan.total::1+.scan.total]];
  1b
  };
.scan.files:" " vs getenv `KDBX_SOURCES;
.scan.read each .scan.files;
-1 "KDBX_SYNTAX files=",(string count .scan.files)," expressions=",(string .scan.total)," errors=",string .scan.errors;
if[0<.scan.errors;exit 1];
-1 "KDBX_SYNTAX_OK";
exit 0;
