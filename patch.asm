; Build params: ------------------------------------------------------------------------------
DISABLE_CHECKSUM_CHECK				set 1

; Constants: ---------------------------------------------------------------------------------
	MD_PLUS_OVERLAY_PORT:			equ $0003F7FA
	MD_PLUS_CMD_PORT:				equ $0003F7FE
	MD_PLUS_RESPONSE_PORT:			equ $0003F7FC

	RESET_VECTOR_ORIGINAL:			equ $00000208

	OFFSET_RESET_VECTOR:			equ $00000004
	OFFSET_CHECKSUM_CHECK:			equ $00000348
	OFFSET_PAUSE_COMMAND_ENTRY:		equ $00040070
	OFFSET_PLAY_COMMAND_ENTRY:		equ $00040488
	OFFSET_PLAY_LEAVE_EARLY:		equ $00040542
	OFFSET_PLAY_EXIT_CODE:			equ $000409E8

; Overrides: ---------------------------------------------------------------------------------
	if DISABLE_CHECKSUM_CHECK
	org OFFSET_CHECKSUM_CHECK
	bra *+$B8
	endif

	org OFFSET_RESET_VECTOR
	dc.l DETOUR_RESET_VECTOR

	org OFFSET_PLAY_COMMAND_ENTRY
	jsr DETOUR_PLAY_COMMAND
	nop

	org OFFSET_PAUSE_COMMAND_ENTRY
	jsr DETOUR_PAUSE_COMMAND

	org OFFSET_PLAY_LEAVE_EARLY
	jmp OFFSET_PLAY_EXIT_CODE	; Ensures the audio driver only gets a single, empty channel to play.
								; Actually playing empty data instead of being disabled, fixes a timing issue
								; causing graphical glitches on the level end screen

; Detours: -----------------------------------------------------------------------------------

	org $001F4BC0
DETOUR_RESET_VECTOR
		move.w #$1300,D0								; Move MD+ stop command into D1
		jsr	WRITE_MD_PLUS_FUNCTION
		incbin "intro.bin"								; Show MD+ intro screen
		jmp	RESET_VECTOR_ORIGINAL					; Return to game's original entry point

	org $0003AB30

DETOUR_PLAY_COMMAND:
	andi.w #$00FF,D0            ; Remove upper byte from D0
    cmpi.b #$D,D0               ; Don't add if greater than 13 because song ids are aligned again suddenly
    bge.s .dontInc
    addi.b #$1,D0
.dontInc
    cmpi.b #$F,D0              ; Sub 1 from the song id if its bigger than 15 because of a gap in id list
    ble.s .dontSub
    subi.b #$1,D0
.dontSub
    cmpi.b #$B,D0
    bne .nonLoopCheck1
    ori.w #$1100,D0           ; Append $11 as command byte (play once)
    bra .endOfCommandCheck
.nonLoopCheck1
    cmpi.b #$C,D0
    bne .nonLoopCheck2
    ori.w #$1100,D0           ; Append $11 as command byte (play once)
    bra .endOfCommandCheck
.nonLoopCheck2
    cmpi.b #$18,D0
    bne .nonLoopCheck3
    ori.w #$1100,D0           ; Append $11 as command byte (play once)
    bra .endOfCommandCheck
.nonLoopCheck3
	cmpi.b #$1A,D0
	bne .addLoopCommand
	ori.w #$1100,D0           ; Append $11 as command byte (play once)
	bra .endOfCommandCheck
.addLoopCommand
    ori.w #$1200,D0           ; Append $12 as command byte (play in loop)
.endOfCommandCheck
    jsr WRITE_MD_PLUS_FUNCTION
	move.w #$10C,D0				; Always play beta song with empty first channel
    jsr $000409f6
    jsr $0004022a
	rts

DETOUR_PAUSE_COMMAND:
	move.b D1,-(SP)
	move.b $0FFA00C,D1
    cmp.b ($0FFD800),D1        ; Check if the play state has changed
    beq .exit
    move.b D1,$0FFD800          ; Put new playstate into RAM
    cmpi.b #$0,D1
    bne .notPlay
.play:
    move.w #$1400,D0
	bra .sendCommand
.notPlay:
	cmpi.b #$2,D1
	bne .pauseWithoutFade
	move.w #$1396,D0
	bra .sendCommand
.pauseWithoutFade
    move.w #$1300,D0
.sendCommand
    jsr WRITE_MD_PLUS_FUNCTION
.exit
	move.b (SP)+,D1
	clr.w D0
    btst #$0,$c(A5)
    rts

; Helper Functions: --------------------------------------------------------------------------

WRITE_MD_PLUS_FUNCTION:
		move.w  #$CD54,(MD_PLUS_OVERLAY_PORT)			; Open interface
		move.w  D0,(MD_PLUS_CMD_PORT)					; Send command to interface
		move.w  #$0000,(MD_PLUS_OVERLAY_PORT)			; Close interface
		rts