if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD settings.q"];
\l settings.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD schema/catalog.q"];
\l schema/catalog.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD storage/parts.q"];
\l storage/parts.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD storage/write.q"];
\l storage/write.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD graphs/base/base.q"];
\l graphs/base/base.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD graphs/mtf/mtf.q"];
\l graphs/mtf/mtf.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD shared/swing.q"];
\l shared/swing.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD graphs/geometry/geometry.q"];
\l graphs/geometry/geometry.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD graphs/patterns/patterns.q"];
\l graphs/patterns/patterns.q
\l graphs/mtf/head.q
\l plan/base.q
\l plan/shapes.q
\l control/meters.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD plan/execute.q"];
\l plan/execute.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD control/events.q"];
\l control/events.q
\l control/history.q
.hist.reset[];
\l control/buffers.q
\l control/maintenance.q
\l control/diagnostics.q
if[(enlist "1")~getenv `KDBX_VERIFY;-1 "KDBX_LOAD api.q"];
\l api.q
