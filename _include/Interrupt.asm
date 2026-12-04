; ===========================================================================
; ---------------------------------------------------------------------------
; Vertical interrupt
; ---------------------------------------------------------------------------

VBlank:
		movem.l	d0-a6,-(sp)				; backup all registers except stack pointer (a7)

		tst.b	(v_vblank_routine).w			; was a VBlank routine set?
		beq.s	VBlank_Exit

		move.w	(vdp_control_port).l,d0			; clear write-pending flag in VDP (prevents issues if 68k was reset while writing a command to VDP)
		move.l	#$40000010,(vdp_control_port).l		; set VDP to VSRAM write mode
		move.l	(v_scrposy_vdp).w,(vdp_data_port).l	; send screen y-axis pos. to VSRAM

		; Wait here in a loop doing nothing for a while. This seems to be a pretty harsh attempt
		; to push CRAM dots outside of the visible view area, due to Sonic 1 not using all
		; the available screen space PAL offers, as they would otherwise be seen at the bottom.
		btst	#sys_pal_bit,(v_megadrive).w		; are we on a PAL machine?
		beq.s	.notPAL					; if not, branch
		move.w	#$700,d0				; intentionally lag the control port to move the CRAM dots on PAL machines
	.waitPAL:
		dbf	d0,.waitPAL

.notPAL:
		move.b	(v_vblank_routine).w,d0			; copy specified VBlank routine to d0
		move.b	#id_VBlank_00,(v_vblank_routine).w	; reset actual routine to return
		move.w	#1,(f_hblank).w				; set HInt flag (unused)
		andi.w	#$3E,d0					; mask out irrelevant bits in VBlank routine
		move.w	VBlank_Index(pc,d0.w),d0		; load address to relevant VBlank routine
		jsr	VBlank_Index(pc,d0.w)			; jump to VBlank routine and then return here

VBlank_Exit:
		addq.l	#1,(v_vblank_count).w			; increment VBlank counter
		jsr	(UpdateMusic).l				; run sound driver to advance music
		movem.l	(sp)+,d0-a6				; restore all backed-up registers
		rte						; return from interrupt and resume normal operation

; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 00 - Return to caller
; ---------------------------------------------------------------------------

VBlank_00:
		rts
; ===========================================================================
VBlank_Index:

vbptr:		macro vblankmode,{INTLABEL}
__LABEL__:	label	*-VBlank_Index
		dc.w	vblankmode-VBlank_Index
		endm

id_VBlank_00:		vbptr	VBlank_00			; $00 - (return to caller)
id_VBlank_Sega:		vbptr	VBlank_Sega			; $02 - Sega Screen
id_VBlank_Title:	vbptr	VBlank_Title			; $04 - Title Screen
id_VBlank_06:		vbptr	VBlank_06			; $06 - (unused)
id_VBlank_Levels:	vbptr	VBlank_Levels			; $08 - Levels, Demos
id_VBlank_SpecialStage:	vbptr	VBlank_SpecialStage		; $0A - Special Stage
id_VBlank_TitleCards:	vbptr	VBlank_TitleCards		; $0C - Title Cards
id_VBlank_0E:		vbptr	VBlank_0E			; $0E - (unused)
id_VBlank_Paused:	vbptr	VBlank_Paused			; $10 - Paused
id_VBlank_PaletteFade:	vbptr	VBlank_PaletteFade		; $12 - Palette Fade
; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 02 - Sega Screen
; ---------------------------------------------------------------------------

VBlank_Sega:
		bsr.w	VBlank_StandardTransfers		; do standard screen transfers
		tst.w	(v_generictimer).w			; is generic timer set?
		beq.w	.end					; if not, branch
		subq.w	#1,(v_generictimer).w			; decrement generic timer
	.end:
		rts
; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 04 - Title Screen, Level Select
; ---------------------------------------------------------------------------

VBlank_Title:
		bsr.w	VBlank_StandardTransfers		; do standard screen transfers
		bsr.w	LoadTilesAsYouMove_BGOnly		; update background tiles as title screen scrolls
		bsr.w	ProcessPLC_9Tiles			; decompress up to 9 Nemesis-compressed tiles

		tst.w	(v_generictimer).w			; is generic timer set?
		beq.w	.end					; if not, branch
		subq.w	#1,(v_generictimer).w			; decrement generic timer
	.end:
		rts
; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 06 - Unused
; ---------------------------------------------------------------------------

VBlank_06:
		bsr.w	VBlank_StandardTransfers		; do standard screen transfers
		rts
; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 10 - While game is paused
; ---------------------------------------------------------------------------

VBlank_Paused:
		cmpi.b	#id_Special,(v_gamemode).w		; is game on special stage?
		beq.w	VBlank_SpecialStage			; if yes, branch
		; fall-through...

; ---------------------------------------------------------------------------
; VBlank 08 - Levels and Demos
; ---------------------------------------------------------------------------

VBlank_Levels:
		bsr.w	ReadJoypads				; read joypads and update buffered inputs in RAM
		stopZ80						; request Z80 stop
		waitZ80						; wait until Z80 has stopped

		writeCRAM	v_palette,0			; write palette buffer to CRAM
		writeVRAM	v_hscrolltablebuffer,vram_hscroll ; transfer H-scroll buffer table to actual H-scroll VRAM

		move.w	#vreg_bgvram|vram_bg>>13,(a5)		; set vram for background plane register
		move.w	(v_hblank_hreg).w,(a5)			; write HBlank trigger scan line for water palette swap to VDP
		move.w	(v_bg3scrposy_vdp).w,(v_bg3scrposy_vdp_dup).w

		writeVRAM	v_spritetablebuffer,vram_sprites  ; transfer sprite buffer table to actual sprites VRAM

		tst.b	(f_sonframechg).w			; has Sonic's sprite changed?
		beq.s	.nochg					; if not, branch
		writeVRAM	v_sgfx_buffer,ArtTile_Sonic*tile_size ; load new Sonic gfx
		move.b	#0,(f_sonframechg).w			; clear Sonic gfx update flag
	.nochg:

		startZ80					; restart Z80
		bsr.w	LoadTilesAsYouMove			; update level tiles while screen is moving
		jsr	(AnimateLevelGfx).l			; updated animated tiles
		jsr	(HUD_Update).l				; update HUD data
		bsr.w	ProcessPLC_3Tiles			; decompress up to 3 Nemesis-compressed tiles (instead of the usual 9)
		moveq	#0,d0
		move.b	(v_lvlcount).w,d0			; get level counter
		move.b	(v_lvlcount2).w,d1			; get secondary level counter
		cmp.b	d0,d1					; compare level counters
		bhs.s	.higherorequal				; if higher or equal, branch
		move.b	d0,(v_lvlcount2).w			; send level counter value to secondary level counter
	.higherorequal:

		move.b	#0,(v_lvlcount).w			; clear level counter
		tst.w	(v_generictimer).w			; is generic timer set?
		beq.w	.end					; if not, branch
		subq.w	#1,(v_generictimer).w			; decrement generic timer
	.end:
		rts
; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 0A - Special Stages
; ---------------------------------------------------------------------------

VBlank_SpecialStage:
		bsr.w	ReadJoypads				; read joypads and update buffered inputs in RAM
		stopZ80						; request Z80 stop
		waitZ80						; wait until Z80 has stopped
		writeCRAM	v_palette,0			; write palette buffer to CRAM
		writeVRAM	v_spritetablebuffer,vram_sprites  ; transfer sprite buffer table to actual sprites VRAM
		writeVRAM	v_hscrolltablebuffer,vram_hscroll ; transfer H-scroll buffer table to actual H-scroll VRAM
		startZ80					; restart Z80

		bsr.w	PalCycle_SS				; advance special stage palette cycle and animate bird/fish graphics

		tst.b	(f_sonframechg).w			; has Sonic's sprite changed?
		beq.s	.nochg					; if not, branch
		writeVRAM	v_sgfx_buffer,ArtTile_Sonic*tile_size ; load new Sonic gfx
		move.b	#0,(f_sonframechg).w			; clear Sonic gfx update flag
	.nochg:

		tst.w	(v_generictimer).w			; is generic timer set?
		beq.w	.end					; if not, branch
		subq.w	#1,(v_generictimer).w			; decrement generic timer
	.end:
		rts
; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 0C - While title cards are displayed (Levels)
; ---------------------------------------------------------------------------

VBlank_TitleCards:
		bsr.w	ReadJoypads				; read joypads and update buffered inputs in RAM
		stopZ80						; request Z80 stop
		waitZ80						; wait until Z80 has stopped
		writeCRAM	v_palette,0			; write palette buffer to CRAM
		writeVRAM	v_spritetablebuffer,vram_sprites  ; transfer sprite buffer table to actual sprites VRAM
		writeVRAM	v_hscrolltablebuffer,vram_hscroll ; transfer H-scroll buffer table to actual H-scroll VRAM
		tst.b	(f_sonframechg).w			; has Sonic's sprite changed?
		beq.s	.nochg					; if not, branch
		writeVRAM	v_sgfx_buffer,ArtTile_Sonic*tile_size ; load new Sonic gfx
		move.b	#0,(f_sonframechg).w			; clear Sonic gfx update flag
	.nochg:

		startZ80					; restart Z80
		bsr.w	LoadTilesAsYouMove			; update level tiles while screen is moving
		jsr	(AnimateLevelGfx).l			; updated animated tiles
		jsr	(HUD_Update).l				; update HUD data
		bsr.w	ProcessPLC_9Tiles			; decompress up to 9 Nemesis-compressed tiles
		rts
; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 0E - Unused
; ---------------------------------------------------------------------------

VBlank_0E:
		bsr.w	VBlank_StandardTransfers		; do standard screen transfers
		bsr.w	ExecuteObjects
		bsr.w	BuildSprites
		addq.b	#1,(v_lvlcount).w			; increase level counter
		move.b	#id_VBlank_0E,(v_vblank_routine).w	; set itself to land back here again if not further altered
		rts
; ===========================================================================
; ---------------------------------------------------------------------------
; VBlank 12 - During palette fades
; ---------------------------------------------------------------------------

VBlank_PaletteFade:
		bsr.w	VBlank_StandardTransfers		; do standard screen transfers
		bra.w	ProcessPLC_9Tiles			; decompress up to 9 Nemesis-compressed tiles
; ===========================================================================
; ---------------------------------------------------------------------------
; Subroutine to perform standard VRAM transfers (palette, sprites, H-scroll)
; ---------------------------------------------------------------------------

VBlank_StandardTransfers:
		bsr.w	ReadJoypads				; read joypads and update buffered inputs in RAM
		stopZ80						; request Z80 stop
		waitZ80						; wait until Z80 has stopped
		writeCRAM	v_palette,0			; write palette buffer to CRAM
		writeVRAM	v_spritetablebuffer,vram_sprites  ; transfer sprite buffer table to actual sprites VRAM
		writeVRAM	v_hscrolltablebuffer,vram_hscroll ; transfer H-scroll buffer table to actual H-scroll VRAM
		startZ80					; restart Z80
		rts
; End of function VBla_StandardTransfers

; ===========================================================================
; ---------------------------------------------------------------------------
; Horizontal interrupt (unused)
; Transfers 68K fading palette to CRAM.
; ---------------------------------------------------------------------------

HBlank:
		tst.w	(f_hblank).w				; is hblank flag enabled?
		beq.s	.return					; if not, branch

		move.l	a5,-(sp)				; backup a5 register
		writeCRAM	v_palette_fading,0		; write fading palette buffer to CRAM
		movem.l	(sp)+,a5				; pop register from stack

		move.w	#0,(f_hblank).w				; clear hblank flag

.return:
		rte						; return from horizontal interrupt and resume normal operation
; End of function HBlank


; ===========================================================================
; ---------------------------------------------------------------------------
; Secondary horizontal interrupt (unused)
; Initializes background plane and sprite locations, loads sprites into VRAM,
; transfers sprite table into sprite VRAM.
; ---------------------------------------------------------------------------

HBlank2:
		tst.w	(f_hblank).w				; is hblank flag enabled?
		beq.s	.return					; if not, branch

		movem.l	d0/a0/a5,-(sp)				; backup d0, a0 and a5 registers
		move.w	#0,(f_hblank).w				; clear hblank flag
		move.w	#vreg_bgvram|(vram_win>>13),(vdp_control_port).l ; set background nametable address
		move.w	#vreg_spritevram|(vram_sprites>>9),(vdp_control_port).l	; set sprite table address
		locVRAM vram_sprites				; set VRAM target location to sprite table
		lea	(v_spritetablebuffer).w,a0		; load sprite table buffer to a0
		lea	(vdp_data_port).l,a5			; load VDP data port to a5
		move.w	#(v_spritetablebuffer_end-v_spritetablebuffer)/4-1,d0 ; set repeat times

.spriteTableToVDP:
		move.l	(a0)+,(a5)				; move sprite table buffer to VDP data port
		dbf	d0,.spriteTableToVDP			; repeat until the entirety of the sprite table buffer has been written

		movem.l	(sp)+,d0/a0/a5				; restore d0, a0 and a5

.return:
		rte						; return from horizontal interrupt and resume normal operation
; End of function HBlank2