/* Cannonball for x68 - X68000 port by Mattsuan-Z@ColtMaz.
   Part of a derivative work of Cannonball (Copyright Chris White and the Cannonball team),
   released under the Cannonball licence (LICENSE / LICENSE.txt). Other notices below are kept as they were. */
.text
.even
.globl road_vblank_irq
.globl road_raster_irq
.lcomm vblank_frame,4
.lcomm vblank_deferred,2
.balignw 16,0x4e71
road_vblank_irq:
 /* Preserve every data/address register across the C callback and its helpers. */
 movem.l %d0-%d7/%a0-%a6,-(%sp)
 addq.l #1,road_vblanks
 /* The raster interrupts of this frame are armed first, and the work of the vertical blank
    (commit, sprite start state) then runs with them enabled: when that work takes longer than
    the blank, the top lines get their raster data late instead of the whole frame losing it. */
 tst.b road_vblank_busy
 beq 3f
 /* the previous blank's work is still running: only restart the raster lines */
 addq.l #1,road_vblank_overruns
 st scenery_dirty                /* the pass that was running is cut off: full start state next time */
 clr.l scenery_scan
 clr.w scenery_owed
 addq.b #1,scenery_gen
 move.l road_active,%d0
 /* 3D scope: the eye of the blank before again (its sprite positions and scrolls stay) */
 tst.b stereo_eye
 beq 8f
 add.l road_rows_r_offset,%d0
8:
 move.l %d0,road_scan
 move.l road_active,%d0
 add.l road_mask_offset,%d0
 move.l %d0,road_mask_scan
 move.w #72,0xe80012
 bclr #5,0xe8800f
 movem.l (%sp)+,%d0-%d7/%a0-%a6
 rte
3:
 st road_vblank_busy
 /* how the pass of the last frame ended (scenery_vblank: may the start state be loaded in part) */
 move.l road_scan,road_scan_end
 tst.b scenery_busy
 sne scenery_unfinished
 tst.w scenery_owed
 beq 4f
 st scenery_unfinished
4:
 move.l road_pending,%d7
 beq 1f
 move.l %d7,road_active
 clr.l road_pending
 addq.l #1,road_shown
1:
 move.l %d7,vblank_frame
 clr.l scenery_scan            /* no line jobs until scenery_vblank has loaded the start state */
 clr.w scenery_owed
 addq.b #1,scenery_gen           /* a job list of the old frame that is still being written stops */
 move.l road_active,%d0
 /* 3D scope: the other eye from this blank on. The shutters ($E8E003, written whole: bit 3 must
    stay 0) open for the eye whose rows, scrolls and sprite positions this blank sets up:
    1 = left eye, 2 = right eye (as the games made for the 3D scope use it). */
 tst.b stereo_on
 beq 8f
 bchg #0,stereo_eye
 moveq #1,%d1
 add.b stereo_eye,%d1
 move.b %d1,0xe8e003
 tst.b stereo_eye
 beq 8f
 add.l road_rows_r_offset,%d0
8:
 move.l %d0,road_scan
 move.l road_active,%d0
 add.l road_mask_offset,%d0
 move.l %d0,road_mask_scan
 move.w #72,0xe80012
 bclr #5,0xe8800f
 /* A raster interrupt below us is still writing a job list of the old frame: the run it is in
    would land after the new start state. Its loop does the work of this blank when it stops. */
 tst.b scenery_busy
 beq 2f
 st vblank_deferred
 movem.l (%sp)+,%d0-%d7/%a0-%a6
 rte
2:
 move.w #0x2500,%sr
 bsr vblank_work
 move.w #0x2600,%sr
 sf road_vblank_busy
 movem.l (%sp)+,%d0-%d7/%a0-%a6
 rte
/* commit of a new frame and the scenery start state; called at mask 5, d0-d1/a0-a1 are lost */
vblank_work:
 move.l vblank_frame,%d0
 beq 1f
 move.l %d0,-(%sp)
 jsr visuals_native_commit
 addq.l #4,%sp
1:
 tst.b stereo_on
 beq 1f
 move.l road_active,-(%sp)
 jsr stereo_vblank               /* 3D scope: the tile layers' scrolls of this eye */
 addq.l #4,%sp
1:
 /* r026: scenery sprites of the shown frame: load the frame-start state, point at its line jobs */
 move.l road_active,-(%sp)
 jsr scenery_vblank
 addq.l #4,%sp
 /* r031: the sound code, 125 times a second */
 jsr audio_vblank
 rts
.balignw 16,0x4e71
road_raster_irq:
 move.l %a0,-(%sp)
#ifdef CBX68_PROF
 /* sampling profiler: count the interrupted PC in 16-byte buckets of the program text */
 move.l %d0,-(%sp)
 move.l 10(%sp),%d0
 sub.l #_start,%d0
 cmp.l prof_text_size,%d0
 bcs 7f
 move.l prof_text_size,%d0
7:
 lsr.l #4,%d0
 lea prof_hist,%a0
 addq.l #1,(%a0,%d0.l*4)
 move.l (%sp)+,%d0
#endif
 addq.l #1,road_irq_count
 move.l road_scan,%a0
 /* r031f: only the register groups that differ from the line before (RoadFrame::row_changed) */
 move.l %d0,-(%sp)
 move.l %a1,-(%sp)
 move.l road_mask_scan,%a1
 move.w (%a1)+,%d0
 move.l %a1,road_mask_scan
 move.l (%sp)+,%a1
 lsr.w #1,%d0
 bcc 1f
 move.l (%a0),0xeb0800
1:
 lsr.w #1,%d0
 bcc 1f
 move.l 4(%a0),0xeb0804
1:
 lsr.w #1,%d0
 bcc 1f
 move.l 8(%a0),0xe80020
 move.l 8(%a0),0xe80024
1:
 lsr.w #1,%d0
 bcc 1f
 move.l 12(%a0),0xe82222
 move.l 16(%a0),0xe82226
1:
 lsr.w #1,%d0
 bcc 1f
 move.l 20(%a0),0xe82242
 move.l 24(%a0),0xe82246
1:
 /* #56: a BG plane that comes on in this row (0xeb0808, mask bit 9, now bit 4) is switched on
    before the graphic palette. On a row where the road moves from the graphic page to a BG plane,
    the palette turns the page to the off-road colour; written first, it showed one line of that
    colour across the screen until the plane came on (XEiJ, pix68k). A plane that goes off keeps
    the old order (palette first, then the switch), for the same reason the other way round.
    (row 0: the row "before" is read from just in front of the rows; every order is right there) */
 btst #4,%d0
 beq 1f
 move.l %d1,-(%sp)
 move.w -4(%a0),%d1            /* road_enable of the row before */
 not.w %d1
 and.w 44(%a0),%d1
 and.w #9,%d1                  /* planes (bit 0: BG0, bit 3: BG1) that come on */
 beq 2f
 move.w 44(%a0),0xeb0808
 bclr #4,%d0                   /* (not written again below) */
2:
 move.l (%sp)+,%d1
1:
 /* r022: graphic palette 240..243 and 247 = road classes 0,1,2,3 and 7 */
 lsr.w #1,%d0
 bcc 1f
 move.l 28(%a0),0xe821e0
 move.l 32(%a0),0xe821e4
 move.w 36(%a0),0xe821ee
1:
 lsr.w #1,%d0
 bcc 1f
 move.w 38(%a0),0xe8001a
1:
 lsr.w #1,%d0
 bcc 1f
 move.w 40(%a0),0xe8001e
1:
 lsr.w #1,%d0
 bcc 1f
 move.w 42(%a0),0xe82600
1:
 lsr.w #1,%d0
 bcc 1f
 move.w 44(%a0),0xeb0808
1:
 /* What is left of the mask word: the number of rows after this one that have no register to
    write and no job list (road_rows_changed). While the job lists run (scenery_scan set) they
    get no interrupt: R09 gets the line of the row after them, the row pointers step over them,
    and their (empty) job lists count as passed, like the lists of rows that had an interrupt.
    While the vertical blank's work is still loading the start state (scenery_scan 0), every
    row keeps its interrupt, so the lists owed when that work ends are taken up a row later. */
 and.l #63,%d0
 beq 6f
 tst.l scenery_scan
 beq 6f
 add.l %d0,road_mask_scan
 add.l %d0,road_mask_scan
 add.w %d0,scenery_owed
#ifdef CBX68_TRACE
 move.w %d0,scenery_idle
#endif
 move.w %d0,-(%sp)
 add.w %d0,%d0
 add.w 46(%a0),%d0             /* the line of the next row, and two more for each row stepped over */
 cmp.w #72+224*2,%d0
 bcs 5f
 move.w #1023,%d0              /* past the last row: no more interrupts in this frame */
5:
 move.w %d0,0xe80012
 moveq #0,%d0
 move.w (%sp)+,%d0
 mulu.w #48,%d0
 lea 48(%a0,%d0.l),%a0
 bra 7f
6:
#ifdef CBX68_TRACE
 clr.w scenery_idle
#endif
 move.w 46(%a0),0xe80012
 lea 48(%a0),%a0
7:
 move.l (%sp)+,%d0
 move.l %a0,road_scan
 /* End of service here: the scenery jobs below run with the interrupt mask at 5, so the next
    raster interrupt (and the other MFP interrupts) can come in while they are written. The
    road registers and R09 of every line are then written on time whatever the jobs take. */
 bclr #6,0xe8800f
 /* r026: scenery sprite jobs of this line: {address, longs-1, data...} ... 0.
    A line whose interrupt arrives while earlier jobs are still being written is only counted
    (scenery_owed); the loop that is running takes it afterwards. */
 tst.l scenery_scan
 beq 2f
 addq.w #1,scenery_owed
#ifdef CBX68_TRACE
 /* how far the jobs are behind: the largest count, and the lines where it is over 3 */
 /* (scenery_idle: the rows the last interrupt stepped over lie ahead, their lists are not behind) */
 move.w scenery_owed,%a0
 sub.w scenery_idle,%a0
 cmp.w #0,%a0
 bge 8f
 sub.l %a0,%a0
8:
 cmp.w scenery_owed_max,%a0
 bls 8f
 move.w %a0,scenery_owed_max
8:
 cmp.w #3,%a0
 bls 8f
 addq.l #1,scenery_late_lines
8:
#endif
 tst.b scenery_busy
 bne 2f
 st scenery_busy
 movem.l %d0-%d2/%a1-%a2,-(%sp)
3:
 /* mask 6 here */
 tst.w scenery_owed
 beq 9f
 subq.w #1,scenery_owed
 move.l scenery_scan,%d0
 beq 9f
 move.l %d0,%a0
 addq.l #4,scenery_scan
#ifdef CBX68_TRACE
 addq.w #1,scenery_line
#endif
 move.l (%a0),%d0
 beq 3b
 move.l %d0,%a1
 move.b scenery_gen,%d2
 move.w #0x2500,%sr
4:
 move.l (%a1)+,%d0
 beq 5f
 cmp.b scenery_gen,%d2          /* a vertical blank came in: the rest belongs to the old frame */
 bne 5f
 move.l %d0,%a2
 move.l (%a1)+,%d1
6:
 move.l (%a1)+,(%a2)+
 dbra %d1,6b
 bra 4b
5:
 move.w #0x2600,%sr
#ifdef CBX68_TRACE
 /* The list of line 16k+3+p (p = 0..10) is for tile row k+1, shown from line 16k+16: it is
    too late when 13-p or more line interrupts have come in since its own. */
 move.w scenery_line,%d0
 subq.w #4,%d0
 and.w #15,%d0
 cmp.w #10,%d0
 bhi 3b
 moveq #13,%d1
 sub.w %d0,%d1
 move.w scenery_owed,%d0
 sub.w scenery_idle,%d0          /* (as above; never below 0) */
 bcc 8f
 moveq #0,%d0
8:
 cmp.w %d0,%d1
 bhi 3b
 addq.l #1,scenery_missed
#endif
 bra 3b
9:
 sf scenery_busy
 tst.b vblank_deferred
 beq 7f
 /* a vertical blank came in while this loop was writing: its work is done here */
 sf vblank_deferred
 move.w #0x2500,%sr
 bsr vblank_work
 move.w #0x2600,%sr
 sf road_vblank_busy
7:
 movem.l (%sp)+,%d0-%d2/%a1-%a2
2:
 move.l (%sp)+,%a0
 rte
