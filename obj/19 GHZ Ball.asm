; ===========================================================================
; ---------------------------------------------------------------------------
; Object 19 - Ball obstacle (GHZ)
; ---------------------------------------------------------------------------

GHZBall:
		moveq	#0,d0
		move.b	obRoutine(a0),d0
		move.w	GHZBall_Index(pc,d0.w),d1
		jmp	GHZBall_Index(pc,d1.w)
; ===========================================================================
GHZBall_Index:
		dc.w	GHZBall_Init-GHZBall_Index
		dc.w	GHZBall_Roll-GHZBall_Index
		dc.w	GHZBall_InAir-GHZBall_Index
		dc.w	GHZBall_Delete-GHZBall_Index
		dc.w	GHZBall_ChkPush-GHZBall_Index
; ===========================================================================

GHZBall_Init:	; Routine 0
		move.b	#48/2,obHeight(a0)			; set height
		move.b	#24/2,obWidth(a0)			; set width
		bsr.w	ObjectFall				; increase gravity and update position
		jsr	(ObjFloorDist).l			; get distance between ball and floor
		tst.w	d1					; has ball hit the floor?
		bpl.s	.hide					; if not, branch
		add.w	d1,obY(a0)				; match object's position with the floor
		move.w	#0,obVelY(a0)				; clear falling speed
		move.b	#8,obRoutine(a0)			; advance to GHZ_Ball_ChkPush
		move.l	#Map_GBall,obMap(a0)			; set mappings
		move.w	#ArtTile_GHZ_Giant_Ball|Tile_Pal3,obGfx(a0) ; set art tile and palette line
		move.b	#sprite_cam_field,obRender(a0)		; set to playfield-positioned mode
		move.b	#3,obPriority(a0)			; set sprite priority
		move.b	#48/2,obActWid(a0)			; set sprite display width
		move.b	#1,obDelayAni(a0)			; set initial frame to check1
		bsr.w	GHZBall_Animate				; run ball's animation scripts

	.hide:
	if FixBugs
		; Fix ball invisibly falling forever if it doesn't have a floor beneath it
		cmpi.w	#$7FF,obY(a0)				; has object fallen below max level height?
		bhi.w	DeleteObject				; if yes, delete it
	endif
		rts						; return (and do NOT display sprite yet)
; ===========================================================================

GHZBall_ChkPush: ; Routine 8
		move.w	#48/2+sonic_solid_width,d1		; SolidObject input: width
		move.w	#48/2,d2				; SolidObject input: height (initial)
		move.w	#48/2,d3				; SolidObject input: height (stood-on)
		move.w	obX(a0),d4				; SolidObject input: object X-position (stood-on)
		bsr.w	SolidObject				; make ball obstacle solid
		btst	#status_pushing_bit,obStatus(a0)	; is the ball being pushed?
		bne.s	.pushed					; if so, branch
		move.w	(v_player+obX).w,d0			; get player's X position
		sub.w	obX(a0),d0				; subtract object position from player's X position
		blo.s	.notouch				; if lower than total value, branch

.pushed:
		move.b	#2,obRoutine(a0)			; advance to GHZBall_Roll
		move.w	#$80,obInertia(a0)			; set initial ball movement to move right

.notouch:
		bsr.w	GHZBall_Animate				; run ball's animation scripts
	if FixBugs=0
		bsr.w	DisplaySprite
	endif
		bra.w	GHZBall_ChkDel				; delete ball if it has gone out of range
; ===========================================================================

GHZBall_Roll:	; Routine 2
		btst	#status_in_air_bit,obStatus(a0)		; is the ball in the air?
		bne.w	GHZBall_InAir				; if so, branch
		bsr.w	GHZBall_Animate				; run ball's animation scripts
		bsr.w	GHZBall_AngleSpeed			; set up ball's inertia and velocities
		bsr.w	SpeedToPos				; update ball's position based on it's current velocities
		move.w	#48/2+sonic_solid_width,d1		; SolidObject input: width
		move.w	#48/2,d2				; SolidObject input: height (initial)
		move.w	#48/2,d3				; SolidObject input: height (stood-on)
		move.w	obX(a0),d4				; SolidObject input: object X-position (stood-on)
		bsr.w	SolidObject				; make ball obstacle solid
		jsr	(Sonic_AnglePos).l			; update ball's current angle as it rolls along the floor
		cmpi.w	#$20,obX(a0)				; has the ball moved 32 pixels or more to the right?
		bhs.s	.faster					; if so, branch
		move.w	#$20,obX(a0)				; hardcode x position
		move.w	#$400,obInertia(a0)			; set ball to move right very fast

.faster:
		btst	#status_in_air_bit,obStatus(a0)		; is the ball in the air?
		beq.s	.onfloor				; if not, branch
		move.w	#-$400,obVelY(a0)			; set ball to bounce upwards

.onfloor:
	if FixBugs=0
		bsr.w	DisplaySprite
	endif
		bra.w	GHZBall_ChkDel				; delete ball if it has gone out of range
; ===========================================================================

GHZBall_InAir:	; Routine 4
		bsr.w	GHZBall_Animate				; run ball's animation scripts
		bsr.w	SpeedToPos				; update ball's position based on it's current velocities
		move.w	#48/2+sonic_solid_width,d1		; SolidObject input: width
		move.w	#48/2,d2				; SolidObject input: height (initial)
		move.w	#48/2,d3				; SolidObject input: height (stood-on)
		move.w	obX(a0),d4				; SolidObject input: object X-position (stood-on)
		bsr.w	SolidObject				; make ball obstacle solid
		jsr	(Sonic_Floor).l				; handle collision with level while airborne
		btst	#status_in_air_bit,obStatus(a0)		; is the ball in the air?
		beq.s	.onfloor				; if not, branch
		move.w	obVelY(a0),d0				; get ball's y velocity
		addi.w	#$28,d0					; increase it
		move.w	d0,obVelY(a0)				; and set back to ball's y velocity
		bra.s	.display
; ===========================================================================

.onfloor:
		nop						; unknown removed code

.display:
	if FixBugs=0
		bsr.w	DisplaySprite
	endif
		bra.w	GHZBall_ChkDel				; delete ball if it has gone out of range
; ===========================================================================

GHZBall_Animate:
		tst.b	obFrame(a0)				; get current frame
		beq.s	.even					; if even, branch
		move.b	#0,obFrame(a0)				; otherwise, set to shiny on odd frames
		rts
; ===========================================================================

.even:
		move.b	obInertia(a0),d0			; get the low byte of current inertia
		beq.s	.delay					; if ball is going nowhere, branch
		bmi.s	.left					; if ball is going left, branch
								; otherwise, do right
		subq.b	#1,obTimeFrame(a0)			; subtract 1 from frame duration
		bpl.s	.delay					; if time remains, branch
		neg.b	d0					; negate frame duration
		addq.b	#8,d0					; increase frame duration by 8
		blo.s	.underright				; if result is below 8, branch
		moveq	#0,d0					; set frame duration to 0

.underright:
		move.b	d0,obTimeFrame(a0)			; set frame duration
		move.b	obDelayAni(a0),d0			; get delay time
		addq.b	#1,d0					; increase it by 1
		cmpi.b	#4,d0					; is the frame above check3?
		bne.s	.not4					; if not, branch
		moveq	#1,d0					; if so, set frame to check1

.not4:
		move.b	d0,obDelayAni(a0)			; set delay time

.delay:
		move.b	obDelayAni(a0),obFrame(a0)		; set delay time as frame
		rts
; ===========================================================================

.left:
		subq.b	#1,obTimeFrame(a0)			; subtract 1 from frame duration
		bpl.s	.delay					; if time remains, branch
		addq.b	#8,d0					; increase frame duration by 8
		blo.s	.underleft				; if result is below 8, branch
		moveq	#0,d0					; set frame duration to 0

.underleft:
		move.b	d0,obTimeFrame(a0)			; set frame duration
		move.b	obDelayAni(a0),d0			; get delay time
		subq.b	#1,d0					; decrease it by 1
		bne.s	.not1					; if the frame is below check1, branch
		moveq	#3,d0					; set frame to check3

.not1:
		move.b	d0,obDelayAni(a0)			; set delay time
		bra.s	.delay
; ===========================================================================

GHZBall_ChkDel:
		out_of_range.w	DeleteObject
	if FixBugs
		bra.w	DisplaySprite
	else
		rts
	endif
; ===========================================================================

GHZBall_Delete:	; Routine 6
		bsr.w	DeleteObject
		rts
; ===========================================================================

GHZBall_AngleSpeed:
		move.b	obAngle(a0),d0				; get ball's current angle in relation to the floor
		bsr.w	CalcSine				; get sine and cosine values based on angle
		move.w	d0,d2					; move sine into an unaltered register
		muls.w	#gravity,d2				; multiply sine value by gravity
		asr.l	#8,d2					; shift result up a byte
		add.w	d2,obInertia(a0)			; set new inertia
		muls.w	obInertia(a0),d1			; multiply cosine value by current ground speed
		asr.l	#8,d1					; shift result up a byte
		move.w	d1,obVelX(a0)				; set new X-velocity
		muls.w	obInertia(a0),d0			; multiply sine value by current ground speed
		asr.l	#8,d0					; shift result up a byte
		move.w	d0,obVelY(a0)				; set new Y-velocity
		rts
; ===========================================================================

Map_GBall:	include "_maps/GHZ Ball.asm"