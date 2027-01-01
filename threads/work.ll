
; Work that waits. A call of an `@async` method is a coroutine of LLVM. What it gives, and who waits for it, is in its
; promise, 16 bytes into its frame: is it done, who goes on then, and the values. Everything goes on, on the thread of `main`.

; when, in what order they came, and the coroutine: the next one first, as a heap that begins at 1
@wyve_async_timers = weak_odr hidden global ptr null
@wyve_async_count = weak_odr hidden global i64 0
@wyve_async_room = weak_odr hidden global i64 0
@wyve_async_order = weak_odr hidden global i64 0

; frames that are done with, by their size in pieces of 64 bytes: the next one takes the last, which is still in the cache
@wyve_async_spare = weak_odr hidden global [17 x ptr] zeroinitializer

define weak_odr hidden ptr @wyve_async_memory(i64 %size) nounwind alwaysinline {
  %up = add i64 %size, 63
  %n = lshr i64 %up, 6
  %small = icmp ule i64 %n, 16
  br i1 %small, label %look, label %new
look:
  %list = getelementptr [17 x ptr], ptr @wyve_async_spare, i64 0, i64 %n
  %spare = load ptr, ptr %list
  %empty = icmp eq ptr %spare, null
  br i1 %empty, label %new, label %take
take:
  %next = load ptr, ptr %spare
  store ptr %next, ptr %list
  ret ptr %spare
new:
  %bytes = shl i64 %n, 6
  %p = call ptr @wyve_async_more(i64 %bytes)
  ret ptr %p
}

define weak_odr hidden ptr @wyve_async_more(i64 %size) nounwind noinline {
  %p = call ptr @malloc(i64 %size)
  %none = icmp eq ptr %p, null
  br i1 %none, label %stop, label %ok
stop:
  call void @llvm.trap()
  unreachable
ok:
  ret ptr %p
}

define weak_odr hidden i64 @wyve_async_now() nounwind {
  %t = alloca [2 x i64]
  %r = call i32 @clock_gettime(i32 1, ptr %t)
  %s = load i64, ptr %t
  %np = getelementptr i64, ptr %t, i64 1
  %n = load i64, ptr %np
  %sn = mul i64 %s, 1000000000
  %now = add i64 %sn, %n
  ret i64 %now
}

; it is done: whoever waits for it goes on, and may take its frame away
define weak_odr hidden void @wyve_async_done(ptr %promise) nounwind {
  store i64 1, ptr %promise
  %wp = getelementptr i64, ptr %promise, i64 1
  %w = load ptr, ptr %wp
  %nobody = icmp eq ptr %w, null
  br i1 %nobody, label %end, label %go
go:
  call void @llvm.coro.resume(ptr %w)
  br label %end
end:
  ret void
}

define weak_odr hidden i1 @wyve_async_is_done(i64 %task) nounwind alwaysinline {
  %p = add i64 %task, 16
  %q = inttoptr i64 %p to ptr
  %d = load i64, ptr %q
  %is = icmp ne i64 %d, 0
  ret i1 %is
}

define weak_odr hidden void @wyve_async_await(i64 %task, ptr %who) nounwind alwaysinline {
  %p = add i64 %task, 24
  %q = inttoptr i64 %p to ptr
  store ptr %who, ptr %q
  ret void
}

; puts %e at place %i of the heap, and tells it so
define weak_odr hidden void @wyve_async_put(ptr %heap, i64 %i, i64 %when, i64 %order, ptr %who) nounwind alwaysinline {
  %e = getelementptr [3 x i64], ptr %heap, i64 %i
  store i64 %when, ptr %e
  %o = getelementptr i64, ptr %e, i64 1
  store i64 %order, ptr %o
  %w = getelementptr i64, ptr %e, i64 2
  store ptr %who, ptr %w
  %place = getelementptr i64, ptr %who, i64 4
  store i64 %i, ptr %place
  ret void
}

define weak_odr hidden i1 @wyve_async_before(i64 %when, i64 %order, ptr %e) nounwind alwaysinline {
  %w = load i64, ptr %e
  %op = getelementptr i64, ptr %e, i64 1
  %o = load i64, ptr %op
  %lt = icmp ult i64 %when, %w
  %eq = icmp eq i64 %when, %w
  %first = icmp ult i64 %order, %o
  %both = and i1 %eq, %first
  %r = or i1 %lt, %both
  ret i1 %r
}

; the place %from is free: finds the one where this belongs, up or down from there
define weak_odr hidden void @wyve_async_settle(i64 %from, i64 %when, i64 %order, ptr %who) nounwind {
entry:
  %heap = load ptr, ptr @wyve_async_timers
  %n = load i64, ptr @wyve_async_count
  br label %up
up:
  %i = phi i64 [ %from, %entry ], [ %half, %rise ]
  %top = icmp ule i64 %i, 1
  br i1 %top, label %down, label %ask
ask:
  %half = lshr i64 %i, 1
  %he = getelementptr [3 x i64], ptr %heap, i64 %half
  %b = call i1 @wyve_async_before(i64 %when, i64 %order, ptr %he)
  br i1 %b, label %rise, label %down
rise:
  %rw = load i64, ptr %he
  %rop = getelementptr i64, ptr %he, i64 1
  %ro = load i64, ptr %rop
  %rhp = getelementptr i64, ptr %he, i64 2
  %rh = load ptr, ptr %rhp
  call void @wyve_async_put(ptr %heap, i64 %i, i64 %rw, i64 %ro, ptr %rh)
  br label %up
down:
  %j = phi i64 [ %i, %up ], [ %i, %ask ], [ %c, %fall ]
  %l = shl i64 %j, 1
  %has = icmp ule i64 %l, %n
  br i1 %has, label %two, label %here
two:
  %r = or i64 %l, 1
  %more = icmp ule i64 %r, %n
  br i1 %more, label %which, label %one
which:
  %lp = getelementptr [3 x i64], ptr %heap, i64 %l
  %rp = getelementptr [3 x i64], ptr %heap, i64 %r
  %rpw = load i64, ptr %rp
  %rpop = getelementptr i64, ptr %rp, i64 1
  %rpo = load i64, ptr %rpop
  %right = call i1 @wyve_async_before(i64 %rpw, i64 %rpo, ptr %lp)
  %pick = select i1 %right, i64 %r, i64 %l
  br label %one
one:
  %c = phi i64 [ %l, %two ], [ %pick, %which ]
  %ce = getelementptr [3 x i64], ptr %heap, i64 %c
  %stay = call i1 @wyve_async_before(i64 %when, i64 %order, ptr %ce)
  br i1 %stay, label %here, label %fall
fall:
  %fw = load i64, ptr %ce
  %fop = getelementptr i64, ptr %ce, i64 1
  %fo = load i64, ptr %fop
  %fhp = getelementptr i64, ptr %ce, i64 2
  %fh = load ptr, ptr %fhp
  call void @wyve_async_put(ptr %heap, i64 %j, i64 %fw, i64 %fo, ptr %fh)
  br label %down
here:
  call void @wyve_async_put(ptr %heap, i64 %j, i64 %when, i64 %order, ptr %who)
  ret void
}

define weak_odr hidden void @wyve_async_add(i64 %when, ptr %who) nounwind {
  %n = load i64, ptr @wyve_async_count
  %room = load i64, ptr @wyve_async_room
  %n1 = add i64 %n, 1
  %full = icmp uge i64 %n1, %room
  br i1 %full, label %grow, label %put
grow:
  %twice = shl i64 %room, 1
  %more = add i64 %twice, 64
  %bytes = mul i64 %more, 24
  %old = load ptr, ptr @wyve_async_timers
  %new = call ptr @realloc(ptr %old, i64 %bytes)
  %none = icmp eq ptr %new, null
  br i1 %none, label %stop, label %grown
stop:
  call void @llvm.trap()
  unreachable
grown:
  store ptr %new, ptr @wyve_async_timers
  store i64 %more, ptr @wyve_async_room
  br label %put
put:
  store i64 %n1, ptr @wyve_async_count
  %o = load i64, ptr @wyve_async_order
  %o1 = add i64 %o, 1
  store i64 %o1, ptr @wyve_async_order
  call void @wyve_async_settle(i64 %n1, i64 %when, i64 %o, ptr %who)
  ret void
}

; the last one takes its place
define weak_odr hidden void @wyve_async_remove(i64 %place) nounwind {
  %heap = load ptr, ptr @wyve_async_timers
  %n = load i64, ptr @wyve_async_count
  %n1 = sub i64 %n, 1
  store i64 %n1, ptr @wyve_async_count
  %last = icmp eq i64 %place, %n
  br i1 %last, label %end, label %fill
fill:
  %e = getelementptr [3 x i64], ptr %heap, i64 %n
  %w = load i64, ptr %e
  %op = getelementptr i64, ptr %e, i64 1
  %o = load i64, ptr %op
  %hp = getelementptr i64, ptr %e, i64 2
  %h = load ptr, ptr %hp
  call void @wyve_async_settle(i64 %place, i64 %w, i64 %o, ptr %h)
  br label %end
end:
  ret void
}

define weak_odr i64 @Wyve$Async_sleepForTimeInterval_(double %seconds) presplitcoroutine nounwind {
entry:
  ; done, who waits, and where it is among the timers, or 0
  %promise = alloca [3 x i64], align 16
  %id = call token @llvm.coro.id(i32 16, ptr %promise, ptr null, ptr null)
  %size = call i64 @llvm.coro.size.i64()
  %mem = call ptr @wyve_async_memory(i64 %size)
  %h = call ptr @llvm.coro.begin(token %id, ptr %mem)
  %placep = getelementptr i64, ptr %promise, i64 2
  call void @llvm.memset.p0.i64(ptr %promise, i8 0, i64 24, i1 false)
  %nanos = fmul double %seconds, 1.0e9
  %long = call i64 @llvm.fptoui.sat.i64.f64(double %nanos)
  %now = call i64 @wyve_async_now()
  %when = call i64 @llvm.uadd.sat.i64(i64 %now, i64 %long)
  %save = call token @llvm.coro.save(ptr %h)
  call void @wyve_async_add(i64 %when, ptr %h)
  %s = call i8 @llvm.coro.suspend(token %save, i1 false)
  switch i8 %s, label %out [i8 0, label %go
                            i8 1, label %clean]
go:
  %last = call token @llvm.coro.save(ptr %h)
  call void @wyve_async_done(ptr %promise)
  %f = call i8 @llvm.coro.suspend(token %last, i1 true)
  switch i8 %f, label %out [i8 0, label %never
                            i8 1, label %clean]
never:
  unreachable
clean:
  %place = load i64, ptr %placep
  %waits = icmp ne i64 %place, 0
  br i1 %waits, label %leave, label %free
leave:
  call void @wyve_async_remove(i64 %place)
  br label %free
free:
  %frame = call ptr @llvm.coro.free(token %id, ptr %h)
  %bytes = call i64 @llvm.coro.size.i64()
  call void @wyve_async_free(ptr %frame, i64 %bytes)
  br label %out
out:
  %e = call i1 @llvm.coro.end(ptr %h, i1 false, token none)
  %task = ptrtoint ptr %h to i64
  ret i64 %task
}

; until this is done, `main` does what comes next
define weak_odr void @Wyve$Async_waitFor_(i64 %task) nounwind {
entry:
  %pause = alloca [2 x i64]
  br label %ask
ask:
  %is = call i1 @wyve_async_is_done(i64 %task)
  br i1 %is, label %end, label %next
end:
  ret void
next:
  %jobs = load i64, ptr @wyve_work_busy
  %no.jobs = icmp eq i64 %jobs, 0
  br i1 %no.jobs, label %alone, label %files
files:
  call void @wyve_work_turn()
  br label %ask
alone:
  %n = load i64, ptr @wyve_async_count
  %none = icmp eq i64 %n, 0
  br i1 %none, label %stop, label %look
stop:
  call void @llvm.trap()
  unreachable
look:
  %heap = load ptr, ptr @wyve_async_timers
  %e = getelementptr [3 x i64], ptr %heap, i64 1
  %when = load i64, ptr %e
  %now = call i64 @wyve_async_now()
  %due = icmp ule i64 %when, %now
  br i1 %due, label %run, label %wait
wait:
  %left = sub i64 %when, %now
  %s = udiv i64 %left, 1000000000
  %most = call i64 @llvm.umin.i64(i64 %s, i64 1000000)
  %ns = urem i64 %left, 1000000000
  store i64 %most, ptr %pause
  %nsp = getelementptr i64, ptr %pause, i64 1
  store i64 %ns, ptr %nsp
  %slept = call i32 @nanosleep(ptr %pause, ptr null)
  br label %ask
run:
  call void @wyve_async_run()
  br label %ask
}

; the first timer is due: who waits for it goes on
define weak_odr hidden void @wyve_async_run() nounwind {
  %heap = load ptr, ptr @wyve_async_timers
  %hp = getelementptr [3 x i64], ptr %heap, i64 1, i64 2
  %h = load ptr, ptr %hp
  call void @wyve_async_remove(i64 1)
  %place = getelementptr i64, ptr %h, i64 4
  store i64 0, ptr %place
  call void @llvm.coro.resume(ptr %h)
  ret void
}

define weak_odr hidden void @wyve_async_free(ptr %frame, i64 %size) nounwind alwaysinline {
  %up = add i64 %size, 63
  %n = lshr i64 %up, 6
  %small = icmp ule i64 %n, 16
  br i1 %small, label %keep, label %free
keep:
  %list = getelementptr [17 x ptr], ptr @wyve_async_spare, i64 0, i64 %n
  %next = load ptr, ptr %list
  store ptr %next, ptr %frame
  store ptr %frame, ptr %list
  ret void
free:
  call void @free(ptr %frame)
  ret void
}

; it stops, with all that it waits for
define weak_odr void @Wyve$Async_drop_(i64 %task) nounwind {
  %none = icmp eq i64 %task, 0
  br i1 %none, label %end, label %go
go:
  %h = inttoptr i64 %task to ptr
  call void @llvm.coro.destroy(ptr %h)
  br label %end
end:
  ret void
}

define weak_odr hidden void @Wyve$Async_giveInt32_at_(ptr %promise, i32 %value, i64 %place) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store i32 %value, ptr %p
  ret void
}

define weak_odr hidden i32 @Wyve$Async_takeInt32_of_(i64 %place, i64 %task) nounwind alwaysinline {
  %h = inttoptr i64 %task to ptr
  %at = add i64 %place, 4
  %p = getelementptr i64, ptr %h, i64 %at
  %v = load i32, ptr %p
  ret i32 %v
}

define weak_odr hidden void @Wyve$Async_giveUInt32_at_(ptr %promise, i32 %value, i64 %place) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store i32 %value, ptr %p
  ret void
}

define weak_odr hidden i32 @Wyve$Async_takeUInt32_of_(i64 %place, i64 %task) nounwind alwaysinline {
  %h = inttoptr i64 %task to ptr
  %at = add i64 %place, 4
  %p = getelementptr i64, ptr %h, i64 %at
  %v = load i32, ptr %p
  ret i32 %v
}

define weak_odr hidden void @Wyve$Async_giveUInt64_at_(ptr %promise, i64 %value, i64 %place) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store i64 %value, ptr %p
  ret void
}

define weak_odr hidden i64 @Wyve$Async_takeUInt64_of_(i64 %place, i64 %task) nounwind alwaysinline {
  %h = inttoptr i64 %task to ptr
  %at = add i64 %place, 4
  %p = getelementptr i64, ptr %h, i64 %at
  %v = load i64, ptr %p
  ret i64 %v
}

define weak_odr hidden void @Wyve$Async_giveFloat_at_(ptr %promise, float %value, i64 %place) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store float %value, ptr %p
  ret void
}

define weak_odr hidden float @Wyve$Async_takeFloat_of_(i64 %place, i64 %task) nounwind alwaysinline {
  %h = inttoptr i64 %task to ptr
  %at = add i64 %place, 4
  %p = getelementptr i64, ptr %h, i64 %at
  %v = load float, ptr %p
  ret float %v
}

define weak_odr hidden void @Wyve$Async_giveDouble_at_(ptr %promise, double %value, i64 %place) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store double %value, ptr %p
  ret void
}

define weak_odr hidden double @Wyve$Async_takeDouble_of_(i64 %place, i64 %task) nounwind alwaysinline {
  %h = inttoptr i64 %task to ptr
  %at = add i64 %place, 4
  %p = getelementptr i64, ptr %h, i64 %at
  %v = load double, ptr %p
  ret double %v
}

define weak_odr hidden void @Wyve$Async_giveByte_at_(ptr %promise, i8 zeroext %value, i64 %place) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store i8 %value, ptr %p
  ret void
}

define weak_odr hidden zeroext i8 @Wyve$Async_takeByte_of_(i64 %place, i64 %task) nounwind alwaysinline {
  %h = inttoptr i64 %task to ptr
  %at = add i64 %place, 4
  %p = getelementptr i64, ptr %h, i64 %at
  %v = load i8, ptr %p
  ret i8 %v
}

define weak_odr hidden void @Wyve$Async_giveInt64_at_(ptr %promise, i64 %value, i64 %place) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store i64 %value, ptr %p
  ret void
}

define weak_odr hidden i64 @Wyve$Async_takeInt64_of_(i64 %place, i64 %task) nounwind alwaysinline {
  %h = inttoptr i64 %task to ptr
  %at = add i64 %place, 4
  %p = getelementptr i64, ptr %h, i64 %at
  %v = load i64, ptr %p
  ret i64 %v
}

define weak_odr hidden void @Wyve$Async_giveBool_at_(ptr %promise, i1 zeroext %value, i64 %place) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store i1 %value, ptr %p
  ret void
}

define weak_odr hidden zeroext i1 @Wyve$Async_takeBool_of_(i64 %place, i64 %task) nounwind alwaysinline {
  %h = inttoptr i64 %task to ptr
  %at = add i64 %place, 4
  %p = getelementptr i64, ptr %h, i64 %at
  %v = load i1, ptr %p
  ret i1 %v
}

define weak_odr hidden void @Wyve$Async_giveAt_string_(ptr %promise, i64 %place, ptr %text.bytes, i64 %text.length) nounwind alwaysinline {
  %at = add i64 %place, 2
  %p = getelementptr i64, ptr %promise, i64 %at
  store ptr %text.bytes, ptr %p
  %n = getelementptr i64, ptr %p, i64 1
  store i64 %text.length, ptr %n
  ret void
}

define weak_odr hidden void @Wyve$Async_bytesAt_into_count_(i64 %address, ptr %into, i64 %count) nounwind alwaysinline {
  %from = inttoptr i64 %address to ptr
  call void @llvm.memcpy.p0.p0.i64(ptr %into, ptr %from, i64 %count, i1 false)
  ret void
}
; Files for tasks. To `kqueue` and `epoll` a file is always ready, and then `read` holds up everything. So a few threads read and write, and the thread
; of `main` goes on. None of them runs anything that is written in Wyve.
;
; Jobs go to them through one pipe and come back through another, as addresses of 8 bytes, which a pipe never cuts. So there is no lock, the one that
; has a job is the only one that looks at it, and `main` can wait for the end of a pipe together with other things. No more than 1024 are on their way at once: so
; neither pipe is ever full, and nobody waits to put something into it while the other one does the same.

; next: in the list of those that wait for their turn. who: the coroutine, or null if nobody waits any more. kind: 0 reads, 1 writes, 2 adds at the end.
; text: for a file that is read a byte that is 0, or 1 if it could not be, and then what is in it. Else what is to be written, which lies behind the path.
%wyve.job = type { ptr, ptr, i64, ptr, ptr, i64, i64 }

@wyve_work_busy = weak_odr hidden global i64 0
@wyve_work_threads = weak_odr hidden global i64 0
@wyve_work_first = weak_odr hidden global ptr null
@wyve_work_last = weak_odr hidden global ptr null
; to the threads and back: the end to read from, and the one to write to
@wyve_work_to = weak_odr hidden global [2 x i32] zeroinitializer
@wyve_work_back = weak_odr hidden global [2 x i32] zeroinitializer

; the address of a job through a pipe. NO: nobody is at the other end
define weak_odr hidden i1 @wyve_work_put(i32 %fd, ptr %job) nounwind {
entry:
  %a = alloca ptr
  store ptr %job, ptr %a
  br label %again
again:
  %n = call i64 @write(i32 %fd, ptr %a, i64 8)
  %done = icmp eq i64 %n, 8
  br i1 %done, label %yes, label %failed
failed:
  ; a signal came in between
  %e = call i32 @wyve_work_errno()
  %signal = icmp eq i32 %e, 4
  br i1 %signal, label %again, label %no
yes:
  ret i1 true
no:
  ret i1 false
}

define weak_odr hidden i32 @wyve_work_errno() nounwind {
  %p = call ptr @__errno_location()
  %e = load i32, ptr %p
  ret i32 %e
}

; all of it, or NO
define weak_odr hidden i1 @wyve_work_all(i32 %fd, ptr %text, i64 %length) nounwind {
entry:
  br label %each
each:
  %at = phi i64 [ 0, %entry ], [ %at, %failed ], [ %next, %some ]
  %end = icmp uge i64 %at, %length
  br i1 %end, label %yes, label %put
put:
  %p = getelementptr i8, ptr %text, i64 %at
  %left = sub i64 %length, %at
  ; a Mac takes less than 2 GB at once
  %most = call i64 @llvm.umin.i64(i64 %left, i64 1073741824)
  %n = call i64 @write(i32 %fd, ptr %p, i64 %most)
  %ok = icmp sgt i64 %n, 0
  br i1 %ok, label %some, label %failed
some:
  %next = add i64 %at, %n
  br label %each
failed:
  %e = call i32 @wyve_work_errno()
  %signal = icmp eq i32 %e, 4
  br i1 %signal, label %each, label %no
yes:
  ret i1 true
no:
  ret i1 false
}

define weak_odr hidden void @wyve_work_read(ptr %job, ptr %path) nounwind {
entry:
  %tp = getelementptr %wyve.job, ptr %job, i64 0, i32 4
  %np = getelementptr %wyve.job, ptr %job, i64 0, i32 5
  %fd = call i32 (ptr, i32, ...) @open(ptr %path, i32 524288)
  %there = icmp sge i32 %fd, 0
  br i1 %there, label %open, label %nothing
open:
  ; what is no file, or is none that knows its length, says something else
  %size = call i64 @lseek(i32 %fd, i64 0, i32 2)
  %back = call i64 @lseek(i32 %fd, i64 0, i32 0)
  %less = add i64 %size, -1
  %known = icmp ult i64 %less, 1099511627775
  ; the byte before it, and one more, so that the end shows
  %whole = add i64 %size, 2
  %first = select i1 %known, i64 %whole, i64 65536
  br label %room
room:
  %had = phi ptr [ null, %open ], [ %text, %full ]
  %has = phi i64 [ %first, %open ], [ %twice, %full ]
  %from = phi i64 [ 1, %open ], [ %next, %full ]
  %text = call ptr @realloc(ptr %had, i64 %has)
  %none = icmp eq ptr %text, null
  br i1 %none, label %lost, label %each
each:
  %at = phi i64 [ %from, %room ], [ %next, %some ], [ %at, %failed ]
  %p = getelementptr i8, ptr %text, i64 %at
  %left = sub i64 %has, %at
  %most = call i64 @llvm.umin.i64(i64 %left, i64 1073741824)
  %n = call i64 @read(i32 %fd, ptr %p, i64 %most)
  %end = icmp eq i64 %n, 0
  br i1 %end, label %done, label %ask
ask:
  %bad = icmp slt i64 %n, 0
  br i1 %bad, label %failed, label %some
some:
  %next = add i64 %at, %n
  %isFull = icmp eq i64 %next, %has
  br i1 %isFull, label %full, label %each
full:
  %twice = shl i64 %has, 1
  br label %room
failed:
  %e = call i32 @wyve_work_errno()
  %signal = icmp eq i32 %e, 4
  br i1 %signal, label %each, label %lost
done:
  %c = call i32 @close(i32 %fd)
  store i8 0, ptr %text
  store ptr %text, ptr %tp
  store i64 %at, ptr %np
  ret void
lost:
  %old = phi ptr [ %had, %room ], [ %text, %failed ]
  call void @free(ptr %old)
  %d = call i32 @close(i32 %fd)
  br label %nothing
nothing:
  ; null: it could not be read
  store ptr null, ptr %tp
  ret void
}

; does one job after the other, and ends with the program
define weak_odr hidden ptr @wyve_work_thread(ptr %nothing) nounwind {
entry:
  %a = alloca ptr
  %in = load i32, ptr @wyve_work_to
  %outp = getelementptr [2 x i32], ptr @wyve_work_back, i64 0, i64 1
  %out = load i32, ptr %outp
  br label %next
next:
  %n = call i64 @read(i32 %in, ptr %a, i64 8)
  %got = icmp eq i64 %n, 8
  br i1 %got, label %do, label %none
none:
  %e = call i32 @wyve_work_errno()
  %signal = icmp eq i32 %e, 4
  %failed = icmp slt i64 %n, 0
  %again = and i1 %signal, %failed
  br i1 %again, label %next, label %leave
leave:
  ret ptr null
do:
  %job = load ptr, ptr %a
  %kp = getelementptr %wyve.job, ptr %job, i64 0, i32 2
  %kind = load i64, ptr %kp
  %pp = getelementptr %wyve.job, ptr %job, i64 0, i32 3
  %path = load ptr, ptr %pp
  %reads = icmp eq i64 %kind, 0
  br i1 %reads, label %read, label %write
read:
  call void @wyve_work_read(ptr %job, ptr %path)
  br label %back
write:
  %adds = icmp eq i64 %kind, 2
  %flags = select i1 %adds, i32 525377, i32 524865
  %fd = call i32 (ptr, i32, ...) @open(ptr %path, i32 %flags, i32 438)
  %there = icmp sge i32 %fd, 0
  br i1 %there, label %put, label %back
put:
  %tp = getelementptr %wyve.job, ptr %job, i64 0, i32 4
  %text = load ptr, ptr %tp
  %lp = getelementptr %wyve.job, ptr %job, i64 0, i32 5
  %length = load i64, ptr %lp
  %ok = call i1 @wyve_work_all(i32 %fd, ptr %text, i64 %length)
  %c = call i32 @close(i32 %fd)
  %closed = icmp eq i32 %c, 0
  %both = and i1 %ok, %closed
  %is = zext i1 %both to i64
  %op = getelementptr %wyve.job, ptr %job, i64 0, i32 6
  store i64 %is, ptr %op
  br label %back
back:
  %sent = call i1 @wyve_work_put(i32 %out, ptr %job)
  br label %next
}

; both ends go when another program takes the place of this one
define weak_odr hidden void @wyve_work_pipe(ptr %two) nounwind {
  %r = call i32 @pipe(ptr %two)
  %bad = icmp ne i32 %r, 0
  br i1 %bad, label %stop, label %ok
stop:
  call void @llvm.trap()
  unreachable
ok:
  %a = load i32, ptr %two
  %bp = getelementptr i32, ptr %two, i64 1
  %b = load i32, ptr %bp
  %x = call i32 (i32, i32, ...) @fcntl(i32 %a, i32 2, i32 1)
  %y = call i32 (i32, i32, ...) @fcntl(i32 %b, i32 2, i32 1)
  ret void
}

; gives a job to the threads. There are four at most, and one more only if all have something to do
define weak_odr hidden void @wyve_work_give(ptr %job) nounwind {
entry:
  %id = alloca ptr
  %busy = load i64, ptr @wyve_work_busy
  %more = add i64 %busy, 1
  store i64 %more, ptr @wyve_work_busy
  %threads = load i64, ptr @wyve_work_threads
  %none = icmp eq i64 %threads, 0
  br i1 %none, label %pipes, label %ask
pipes:
  call void @wyve_work_pipe(ptr @wyve_work_to)
  call void @wyve_work_pipe(ptr @wyve_work_back)
  br label %ask
ask:
  %few = icmp ult i64 %threads, 4
  %idle = icmp ult i64 %busy, %threads
  %not = xor i1 %idle, true
  %start = and i1 %few, %not
  br i1 %start, label %new, label %put
new:
  %r = call i32 @pthread_create(ptr %id, ptr null, ptr @wyve_work_thread, ptr null)
  %ok = icmp eq i32 %r, 0
  br i1 %ok, label %started, label %fewer
started:
  %t = load ptr, ptr %id
  %d = call i32 @pthread_detach(ptr %t)
  %one = add i64 %threads, 1
  store i64 %one, ptr @wyve_work_threads
  br label %put
fewer:
  ; those that are there do it
  br i1 %none, label %stop, label %put
put:
  %toP = getelementptr [2 x i32], ptr @wyve_work_to, i64 0, i64 1
  %to = load i32, ptr %toP
  %sent = call i1 @wyve_work_put(i32 %to, ptr %job)
  br i1 %sent, label %end, label %stop
stop:
  call void @llvm.trap()
  unreachable
end:
  ret void
}

define weak_odr hidden ptr @wyve_work_new(i64 %kind, ptr %path, i64 %pathLength, ptr %text, i64 %length, ptr %who) nounwind {
  ; the job, the path with a zero behind it, and the text
  %a = add i64 %pathLength, 57
  %all = add i64 %a, %length
  %job = call ptr @wyve_async_more(i64 %all)
  call void @llvm.memset.p0.i64(ptr %job, i8 0, i64 56, i1 false)
  %to = getelementptr i8, ptr %job, i64 56
  call void @llvm.memcpy.p0.p0.i64(ptr %to, ptr %path, i64 %pathLength, i1 false)
  %zero = getelementptr i8, ptr %to, i64 %pathLength
  store i8 0, ptr %zero
  %own = getelementptr i8, ptr %zero, i64 1
  call void @llvm.memcpy.p0.p0.i64(ptr %own, ptr %text, i64 %length, i1 false)
  %wp = getelementptr %wyve.job, ptr %job, i64 0, i32 1
  store ptr %who, ptr %wp
  %kp = getelementptr %wyve.job, ptr %job, i64 0, i32 2
  store i64 %kind, ptr %kp
  %pp = getelementptr %wyve.job, ptr %job, i64 0, i32 3
  store ptr %to, ptr %pp
  %tp = getelementptr %wyve.job, ptr %job, i64 0, i32 4
  store ptr %own, ptr %tp
  %lp = getelementptr %wyve.job, ptr %job, i64 0, i32 5
  store i64 %length, ptr %lp
  %busy = load i64, ptr @wyve_work_busy
  %full = icmp uge i64 %busy, 1024
  br i1 %full, label %wait, label %give
give:
  call void @wyve_work_give(ptr %job)
  ret ptr %job
wait:
  %last = load ptr, ptr @wyve_work_last
  %empty = icmp eq ptr %last, null
  %place = select i1 %empty, ptr @wyve_work_first, ptr %last
  store ptr %job, ptr %place
  store ptr %job, ptr @wyve_work_last
  ret ptr %job
}

define weak_odr hidden void @wyve_work_free(ptr %job) nounwind {
  %kp = getelementptr %wyve.job, ptr %job, i64 0, i32 2
  %kind = load i64, ptr %kp
  %reads = icmp eq i64 %kind, 0
  br i1 %reads, label %text, label %end
text:
  %tp = getelementptr %wyve.job, ptr %job, i64 0, i32 4
  %t = load ptr, ptr %tp
  call void @free(ptr %t)
  br label %end
end:
  call void @free(ptr %job)
  ret void
}

; waits until a job is done or a timer is due, and lets those go on who waited. Only called while there are jobs
define weak_odr hidden void @wyve_work_turn() nounwind {
entry:
  %ask = alloca [2 x i32]
  %jobs = alloca [64 x ptr]
  %count = load i64, ptr @wyve_async_count
  %none = icmp eq i64 %count, 0
  br i1 %none, label %poll, label %timer
timer:
  %heap = load ptr, ptr @wyve_async_timers
  %e = getelementptr [3 x i64], ptr %heap, i64 1
  %when = load i64, ptr %e
  %now = call i64 @wyve_async_now()
  %left = call i64 @llvm.usub.sat.i64(i64 %when, i64 %now)
  %up = call i64 @llvm.uadd.sat.i64(i64 %left, i64 999999)
  %ms = udiv i64 %up, 1000000
  %most = call i64 @llvm.umin.i64(i64 %ms, i64 1000000000)
  %short = trunc i64 %most to i32
  br label %poll
poll:
  %wait = phi i32 [ -1, %entry ], [ %short, %timer ]
  %waits = icmp ne i32 %wait, 0
  br i1 %waits, label %flush, label %look
flush:
  br label %look
look:
  %back = load i32, ptr @wyve_work_back
  store i32 %back, ptr %ask
  %what = getelementptr i32, ptr %ask, i64 1
  ; POLLIN, and nothing said yet
  store i32 1, ptr %what
  %r = call i32 @poll(ptr %ask, i64 1, i32 %wait)
  %ready = icmp sgt i32 %r, 0
  br i1 %ready, label %take, label %timers
take:
  %n = call i64 @read(i32 %back, ptr %jobs, i64 512)
  %some = icmp sgt i64 %n, 0
  br i1 %some, label %go, label %timers
go:
  %many = lshr i64 %n, 3
  br label %each
each:
  %i = phi i64 [ 0, %go ], [ %i1, %done ]
  %jp = getelementptr ptr, ptr %jobs, i64 %i
  %job = load ptr, ptr %jp
  %busy = load i64, ptr @wyve_work_busy
  %less = sub i64 %busy, 1
  store i64 %less, ptr @wyve_work_busy
  %first = load ptr, ptr @wyve_work_first
  %empty = icmp eq ptr %first, null
  br i1 %empty, label %who, label %another
another:
  ; one that waited for its turn
  %next = load ptr, ptr %first
  store ptr %next, ptr @wyve_work_first
  store ptr null, ptr %first
  %isLast = icmp eq ptr %next, null
  br i1 %isLast, label %nobody, label %give
nobody:
  store ptr null, ptr @wyve_work_last
  br label %give
give:
  call void @wyve_work_give(ptr %first)
  br label %who
who:
  %wp = getelementptr %wyve.job, ptr %job, i64 0, i32 1
  %w = load ptr, ptr %wp
  %gone = icmp eq ptr %w, null
  br i1 %gone, label %free, label %resume
free:
  call void @wyve_work_free(ptr %job)
  br label %done
resume:
  ; the job is its own from now on. Others of these may be stopped by it: then there is nobody who waits for them
  call void @llvm.coro.resume(ptr %w)
  br label %done
done:
  %i1 = add i64 %i, 1
  %more = icmp ult i64 %i1, %many
  br i1 %more, label %each, label %timers
timers:
  %c = load i64, ptr @wyve_async_count
  %no = icmp eq i64 %c, 0
  br i1 %no, label %end, label %due
due:
  %h = load ptr, ptr @wyve_async_timers
  %f = getelementptr [3 x i64], ptr %h, i64 1
  %t = load i64, ptr %f
  %n2 = call i64 @wyve_async_now()
  %is = icmp ule i64 %t, %n2
  br i1 %is, label %run, label %end
run:
  call void @wyve_async_run()
  br label %end
end:
  ret void
}

; Gives a string: 0 and what is in the file, or 1 if it could not be read. For what is written 0 or 1 alone.
define weak_odr i64 @Wyve$Async_workOf_path_text_(i64 %kind, ptr %path.bytes, i64 %path.length, ptr %text.bytes, i64 %text.length) presplitcoroutine nounwind {
entry:
  ; done, who waits, and the string
  %promise = alloca [4 x i64], align 16
  %jobp = alloca ptr
  %small = alloca i8
  %id = call token @llvm.coro.id(i32 16, ptr %promise, ptr null, ptr null)
  %size = call i64 @llvm.coro.size.i64()
  %mem = call ptr @wyve_async_memory(i64 %size)
  %h = call ptr @llvm.coro.begin(token %id, ptr %mem)
  call void @llvm.memset.p0.i64(ptr %promise, i8 0, i64 32, i1 false)
  store i8 1, ptr %small
  %smallp = getelementptr i64, ptr %promise, i64 2
  store ptr %small, ptr %smallp
  %onep = getelementptr i64, ptr %promise, i64 3
  store i64 1, ptr %onep
  %save = call token @llvm.coro.save(ptr %h)
  %job = call ptr @wyve_work_new(i64 %kind, ptr %path.bytes, i64 %path.length, ptr %text.bytes, i64 %text.length, ptr %h)
  store ptr %job, ptr %jobp
  %s = call i8 @llvm.coro.suspend(token %save, i1 false)
  switch i8 %s, label %out [i8 0, label %go
                            i8 1, label %leave]
go:
  %j = load ptr, ptr %jobp
  %kp = getelementptr %wyve.job, ptr %j, i64 0, i32 2
  %k = load i64, ptr %kp
  %reads = icmp eq i64 %k, 0
  br i1 %reads, label %read, label %wrote
read:
  %tp = getelementptr %wyve.job, ptr %j, i64 0, i32 4
  %t = load ptr, ptr %tp
  %cannot = icmp eq ptr %t, null
  br i1 %cannot, label %ready, label %has
has:
  store ptr %t, ptr %smallp
  %lp = getelementptr %wyve.job, ptr %j, i64 0, i32 5
  %l = load i64, ptr %lp
  store i64 %l, ptr %onep
  br label %ready
wrote:
  %okp = getelementptr %wyve.job, ptr %j, i64 0, i32 6
  %ok = load i64, ptr %okp
  %failed = icmp eq i64 %ok, 0
  %byte = zext i1 %failed to i8
  store i8 %byte, ptr %small
  br label %ready
ready:
  %last = call token @llvm.coro.save(ptr %h)
  call void @wyve_async_done(ptr %promise)
  %f = call i8 @llvm.coro.suspend(token %last, i1 true)
  switch i8 %f, label %out [i8 0, label %never
                            i8 1, label %clean]
never:
  unreachable
leave:
  ; a thread may have it now, and it frees itself when it comes back
  %lj = load ptr, ptr %jobp
  %wp = getelementptr %wyve.job, ptr %lj, i64 0, i32 1
  store ptr null, ptr %wp
  br label %free
clean:
  %cj = load ptr, ptr %jobp
  call void @wyve_work_free(ptr %cj)
  br label %free
free:
  %frame = call ptr @llvm.coro.free(token %id, ptr %h)
  %bytes = call i64 @llvm.coro.size.i64()
  call void @wyve_async_free(ptr %frame, i64 %bytes)
  br label %out
out:
  %e = call i1 @llvm.coro.end(ptr %h, i1 false, token none)
  %task = ptrtoint ptr %h to i64
  ret i64 %task
}
declare void @llvm.trap()
declare void @llvm.memset.p0.i64(ptr nocapture writeonly, i8, i64, i1 immarg)
declare void @llvm.memcpy.p0.p0.i64(ptr noalias nocapture writeonly, ptr noalias nocapture readonly, i64, i1 immarg)
declare noalias ptr @malloc(i64)
declare void @free(ptr)
declare i64 @write(i32, ptr, i64)
declare i64 @llvm.usub.sat.i64(i64, i64)
declare i64 @llvm.umin.i64(i64, i64)
declare i32 @pthread_create(ptr, ptr, ptr, ptr)
declare i32 @pthread_detach(ptr)
declare i32 @open(ptr, i32, ...)
declare i64 @lseek(i32, i64, i32)
declare i64 @read(i32, ptr, i64)
declare i32 @close(i32)
declare i32 @clock_gettime(i32, ptr)
declare token @llvm.coro.id(i32, ptr, ptr, ptr)
declare i64 @llvm.coro.size.i64()
declare ptr @llvm.coro.begin(token, ptr)
declare token @llvm.coro.save(ptr)
declare i8 @llvm.coro.suspend(token, i1)
declare ptr @llvm.coro.free(token, ptr)
declare i1 @llvm.coro.end(ptr, i1, token)
declare void @llvm.coro.resume(ptr)
declare void @llvm.coro.destroy(ptr)
declare i64 @llvm.fptoui.sat.i64.f64(double)
declare i64 @llvm.uadd.sat.i64(i64, i64)
declare ptr @realloc(ptr, i64)
declare i32 @nanosleep(ptr, ptr)
declare i32 @pipe(ptr)
declare i32 @fcntl(i32, i32, ...)
declare i32 @poll(ptr, i64, i32)
declare ptr @__errno_location()
