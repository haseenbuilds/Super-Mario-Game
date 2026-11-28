; =====================================================================
; MODULE 7 : KEYBOARD INTERRUPT HANDLER (INT 09h)
; =====================================================================
; keys[code] = 1 while held, hit[code] = 1 when newly pressed. E0h prefix ignored.
kbisr:  push ax
        push bx
        in   al,0x60                    ; scan code
        cmp  al,0xE0
        je   kb_eoi
        cmp  al,0xE1
        je   kb_eoi
        mov  bl,al
        and  bl,0x7F
        xor  bh,bh                      ; bx = code without the release bit
        test al,0x80
        jnz  kb_release
        cmp  byte [cs:keys+bx],0
        jne  kb_held
        mov  byte [cs:hit+bx],1         ; newly pressed
kb_held:mov  byte [cs:keys+bx],1
        jmp  kb_eoi
kb_release:
        mov  byte [cs:keys+bx],0
kb_eoi: mov  al,0x20
        out  0x20,al                    ; end of interrupt
        pop  bx
        pop  ax
        iret

; TestHit(code) : AX = 1 if the key was newly pressed since last asked (then cleared)
TestHit:
        push bp
        mov  bp,sp
        push bx
        mov  bx,[bp+4]
        xor  ax,ax
        mov  al,[hit+bx]
        mov  byte [hit+bx],0
        pop  bx
        pop  bp
        ret  2

; SetState(n) : change the game state and forget old key presses
SetState:
        push bp
        mov  bp,sp
        push ax
        push cx
        push di
        push es
        mov  ax,[bp+4]
        mov  [state],ax
        push ds
        pop  es
        mov  di,hit
        mov  cx,128
        xor  al,al
        cld
        rep  stosb
        pop  es
        pop  di
        pop  cx
        pop  ax
        pop  bp
        ret  2

; =====================================================================
; MODULE 8 : TIMER INTERRUPT AND GAME CLOCK
; =====================================================================
; timerisr : about 30 ticks per second. Counts ticks and seconds, then chains.
timerisr:
        inc  word [cs:ticks]
        inc  word [cs:subsec]
        cmp  word [cs:subsec],30
        jb   tm_chain
        mov  word [cs:subsec],0
        inc  word [cs:secs]
tm_chain:
        jmp  far [cs:oldtimer]          ; original handler sends the EOI and does IRET

; HookInterrupts : save old vectors, install keyboard + timer, set timer to 30 Hz
HookInterrupts:
        push ax
        push es
        xor  ax,ax
        mov  es,ax
        mov  ax,[es:9*4]
        mov  [oldkb],ax
        mov  ax,[es:9*4+2]
        mov  [oldkb+2],ax
        mov  ax,[es:8*4]
        mov  [oldtimer],ax
        mov  ax,[es:8*4+2]
        mov  [oldtimer+2],ax
        cli
        mov  word [es:9*4],kbisr
        mov  [es:9*4+2],cs
        mov  word [es:8*4],timerisr
        mov  [es:8*4+2],cs
        mov  al,0x36                    ; PIT channel 0, mode 3
        out  0x43,al
        mov  ax,39772                   ; 1193182 / 39772 = about 30 Hz
        out  0x40,al
        mov  al,ah
        out  0x40,al
        sti
        pop  es
        pop  ax
        ret

; UnhookInterrupts : give back keyboard and timer vectors and the 18.2 Hz rate
UnhookInterrupts:
        push ax
        push es
        xor  ax,ax
        mov  es,ax
        cli
        mov  ax,[oldkb]
        mov  [es:9*4],ax
        mov  ax,[oldkb+2]
        mov  [es:9*4+2],ax
        mov  ax,[oldtimer]
        mov  [es:8*4],ax
        mov  ax,[oldtimer+2]
        mov  [es:8*4+2],ax
        mov  al,0x36
        out  0x43,al
        xor  al,al
        out  0x40,al
        out  0x40,al                    ; divisor 0 = 65536 = 18.2 Hz
        sti
        pop  es
        pop  ax
        ret

; =====================================================================
; MODULE 9 : PLAYER MOVEMENT AND PHYSICS (8.8 fixed point)
; =====================================================================
; GetHeroX / GetHeroY : AX = whole-pixel x of the sprite / y of the feet line
GetHeroX:
        mov  al,[hx_lo+1]
        mov  ah,[hx_hi]
        ret
GetHeroY:
        mov  al,[hy_lo+1]
        mov  ah,[hy_hi]
        ret

; HeroHeight : AX = 16 for Small Mario, 32 for Super Mario
HeroHeight:
        mov  ax,16
        cmp  word [h_hp],2
        jne  hh_done
        mov  ax,32
hh_done:ret

; AddFixed(ptr, vel) : 32-bit position at [ptr] += signed 8.8 speed (ADD + ADC)
AddFixed:
        push bp
        mov  bp,sp
        push ax
        push bx
        push dx
        mov  bx,[bp+6]
        mov  ax,[bp+4]
        xor  dx,dx
        test ax,0x8000
        jz   af_add
        mov  dx,0xFFFF                  ; sign extension
af_add: add  [bx],ax
        adc  [bx+2],dx
        pop  dx
        pop  bx
        pop  ax
        pop  bp
        ret  4

; SetFixed(ptr, pixels) : store a whole-pixel value with zero fraction
SetFixed:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push dx
        mov  bx,[bp+6]
        mov  ax,[bp+4]
        mov  dx,ax
        mov  cl,8
        sar  dx,cl
        mov  [bx+2],dx                  ; high word = pixels >> 8
        shl  ax,cl
        mov  [bx],ax                    ; low word = pixels << 8
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  4

SetHeroX:                               ; SetHeroX(pixels)
        push bp
        mov  bp,sp
        push ax
        mov  ax,hx_lo
        push ax
        push word [bp+4]
        call SetFixed
        pop  ax
        pop  bp
        ret  2
SetHeroY:                               ; SetHeroY(pixels)
        push bp
        mov  bp,sp
        push ax
        mov  ax,hy_lo
        push ax
        push word [bp+4]
        call SetFixed
        pop  ax
        pop  bp
        ret  2

; UpdateHero : step 3 of the frame - input, gravity, move x then y with collision
UpdateHero:
        push ax
        call GetHeroY
        mov  [h_prevfeet],ax            ; needed by the stomp test
        mov  word [stomped],0
        call HeroInputX
        call HeroJumpGravity
        call HeroMoveX
        call HeroMoveY
        call HeroGroundCheck
        pop  ax
        ret

; HeroInputX : acceleration, braking, friction, speed limits
HeroInputX:
        push ax
        mov  ax,[c_walk]
        mov  [lim_p],ax
        mov  ax,[c_walk_n]
        mov  [lim_n],ax
        cmp  byte [keys+0x2A],0         ; Left Shift = run
        je   hix_dir
        mov  ax,[c_run]
        mov  [lim_p],ax
        mov  ax,[c_run_n]
        mov  [lim_n],ax
hix_dir:mov  al,[keys+0x4D]             ; Right arrow
        mov  ah,[keys+0x4B]             ; Left arrow
        cmp  al,ah
        jne  hix_move
        jmp  hix_fric                   ; none or both held: friction
hix_move:
        cmp  al,0
        je   hix_left
        mov  word [h_face],0
        mov  ax,[hvx]
        cmp  ax,0
        jge  hix_racc
        add  ax,[c_brake]               ; moving left: brake faster
        jmp  hix_rlim
hix_racc:
        add  ax,[c_accel]
hix_rlim:
        cmp  ax,[lim_p]
        jle  hix_rst
        mov  ax,[lim_p]
hix_rst:mov  [hvx],ax
        jmp  hix_done
hix_left:
        mov  word [h_face],1
        mov  ax,[hvx]
        cmp  ax,0
        jle  hix_lacc
        sub  ax,[c_brake]
        jmp  hix_llim
hix_lacc:
        sub  ax,[c_accel]
hix_llim:
        cmp  ax,[lim_n]
        jge  hix_lst
        mov  ax,[lim_n]
hix_lst:mov  [hvx],ax
        jmp  hix_done
hix_fric:
        mov  ax,[hvx]
        cmp  ax,0
        jg   hix_fpos
        jl   hix_fneg
        jmp  hix_done
hix_fpos:
        sub  ax,[c_fric]
        jge  hix_fst
        xor  ax,ax
        jmp  hix_fst
hix_fneg:
        add  ax,[c_fric]
        jle  hix_fst
        xor  ax,ax
hix_fst:mov  [hvx],ax
hix_done:
        pop  ax
        ret

; HeroJumpGravity : jump (ground only), variable jump height, gravity
HeroJumpGravity:
        push ax
        mov  ax,0x39                    ; Space
        push ax
        call TestHit                    ; newly pressed?
        cmp  ax,0
        je   hjg_cut
        cmp  word [h_ground],0
        je   hjg_cut                    ; no double jump
        mov  ax,[c_jump]
        mov  [hvy],ax
        mov  word [h_ground],0
hjg_cut:cmp  byte [keys+0x39],0
        jne  hjg_grav                   ; Space still held
        mov  ax,[hvy]
        cmp  ax,0
        jge  hjg_grav                   ; not rising
        cmp  ax,[c_cut]
        jge  hjg_grav                   ; already slower than cut-off
        mov  ax,[c_cut]
        mov  [hvy],ax
hjg_grav:
        mov  ax,[hvy]
        add  ax,[c_grav]
        cmp  ax,[c_fall]
        jle  hjg_st
        mov  ax,[c_fall]
hjg_st: mov  [hvy],ax
        pop  ax
        ret

; HeroMoveX : move horizontally, stop at level end and at solid walls
HeroMoveX:
        push ax
        push cx
        mov  ax,hx_lo
        push ax
        push word [hvx]
        call AddFixed
        call GetHeroX
        cmp  ax,944                     ; right end of the level
        jle  hmx_chk
        mov  ax,944
        push ax
        call SetHeroX
        mov  word [hvx],0
hmx_chk:call HeroBox
        call BoxHitsSolid
        cmp  ax,0
        je   hmx_done
        cmp  word [hvx],0
        jl   hmx_left
        call GetHeroX                   ; moving right: right edge against the wall
        add  ax,13
        mov  cl,4
        shr  ax,cl
        shl  ax,cl
        sub  ax,14
        jmp  hmx_set
hmx_left:
        call GetHeroX                   ; moving left: left edge against the wall
        add  ax,2
        mov  cl,4
        shr  ax,cl
        inc  ax
        shl  ax,cl
        sub  ax,2
hmx_set:push ax
        call SetHeroX
        mov  word [hvx],0
hmx_done:
        pop  cx
        pop  ax
        ret

; HeroMoveY : move vertically; land on floors, bump heads (triggers blocks)
HeroMoveY:
        push ax
        push bx
        push cx
        mov  ax,hy_lo
        push ax
        push word [hvy]
        call AddFixed
        call HeroBox
        call BoxHitsSolid
        cmp  ax,0
        je   hmy_done
        cmp  word [hvy],0
        jl   hmy_head
        call GetHeroY                   ; landing: feet on top of the tile row
        dec  ax
        mov  cl,4
        shr  ax,cl
        shl  ax,cl
        push ax
        call SetHeroY
        mov  word [hvy],0
        jmp  hmy_done
hmy_head:
        mov  ax,[box_t]                 ; row of the tile above the head
        mov  cl,4
        shr  ax,cl
        mov  bx,ax
        call GetHeroX
        add  ax,8                       ; centre of the head
        shr  ax,cl
        push ax                         ; column
        push bx                         ; row
        call HitBlock
        inc  bx
        mov  ax,bx
        shl  ax,cl                      ; bottom edge of that tile row
        mov  bx,ax
        call HeroHeight
        add  ax,bx                      ; new feet = new top + height
        push ax
        call SetHeroY
        mov  word [hvy],0
hmy_done:
        pop  cx
        pop  bx
        pop  ax
        ret

; HeroGroundCheck : on_ground = solid tile directly below the feet
HeroGroundCheck:
        push ax
        call HeroBox
        inc  word [box_t]
        inc  word [box_b]
        call BoxHitsSolid
        mov  [h_ground],ax
        cmp  ax,0
        je   hgc_done
        mov  word [h_chain],0           ; landing resets the stomp chain
hgc_done:
        pop  ax
        ret

; =====================================================================
; MODULE 10 : COLLISION DETECTION
; =====================================================================
; HeroBox : hitbox 12 wide (x+2 .. x+13), height 16 or 32 -> box_l/t/r/b
HeroBox:
        push ax
        push bx
        call GetHeroX
        mov  bx,ax
        add  ax,2
        mov  [box_l],ax
        add  bx,13
        mov  [box_r],bx
        call GetHeroY
        mov  bx,ax                      ; bx = feet
        dec  ax
        mov  [box_b],ax                 ; bottom = feet - 1
        call HeroHeight
        sub  bx,ax
        mov  [box_t],bx                 ; top = feet - height
        pop  bx
        pop  ax
        ret

; BoxHitsSolid : AX = 1 if the box box_l..box_r, box_t..box_b touches a solid tile
BoxHitsSolid:
        push dx
        mov  dx,[box_t]
bhs_row:mov  ax,[box_l]
        push ax
        push dx
        call SolidAt
        cmp  ax,0
        jne  bhs_out
        mov  ax,[box_r]
        push ax
        push dx
        call SolidAt
        cmp  ax,0
        jne  bhs_out
        cmp  dx,[box_b]
        jge  bhs_out                    ; ax is 0 here
        add  dx,16
        cmp  dx,[box_b]
        jle  bhs_row
        mov  dx,[box_b]
        jmp  bhs_row
bhs_out:pop  dx
        ret

; RectOverlap(x1,y1,w1,h1,x2,y2,w2,h2) : AX = 1 if the rectangles overlap
RectOverlap:
        push bp
        mov  bp,sp
        push bx
        mov  ax,[bp+18]                 ; x1
        mov  bx,[bp+10]
        add  bx,[bp+6]                  ; x2 + w2
        cmp  ax,bx
        jge  ro_no
        mov  ax,[bp+10]                 ; x2
        mov  bx,[bp+18]
        add  bx,[bp+14]                 ; x1 + w1
        cmp  ax,bx
        jge  ro_no
        mov  ax,[bp+16]                 ; y1
        mov  bx,[bp+8]
        add  bx,[bp+4]                  ; y2 + h2
        cmp  ax,bx
        jge  ro_no
        mov  ax,[bp+8]                  ; y2
        mov  bx,[bp+16]
        add  bx,[bp+12]                 ; y1 + h1
        cmp  ax,bx
        jge  ro_no
        mov  ax,1
        jmp  ro_out
ro_no:  xor  ax,ax
ro_out: pop  bx
        pop  bp
        ret  16

; CollectTiles : coins (+200) and flag pole touched, tested with the hitbox
CollectTiles:
        push ax
        push dx
        call HeroBox
        mov  dx,[box_t]
ct_row: mov  ax,[box_l]
        push ax
        push dx
        call CheckPoint
        mov  ax,[box_r]
        push ax
        push dx
        call CheckPoint
        cmp  dx,[box_b]
        jge  ct_done
        add  dx,16
        cmp  dx,[box_b]
        jle  ct_row
        mov  dx,[box_b]
        jmp  ct_row
ct_done:pop  dx
        pop  ax
        ret

; CheckPoint(px, py) : coin tile -> collect, flag tile -> flag_hit = 1
CheckPoint:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push dx
        push word [bp+6]
        push word [bp+4]
        call GetTile
        cmp  ax,11
        je   cp_coin
        cmp  ax,12
        je   cp_flag
        cmp  ax,14
        je   cp_flag
        jmp  cp_done
cp_flag:mov  word [flag_hit],1
        jmp  cp_done
cp_coin:mov  ax,[bp+4]
        mov  cl,4
        shr  ax,cl                      ; row
        mov  dl,60
        mul  dl
        mov  bx,[bp+6]
        shr  bx,cl                      ; column
        add  bx,ax
        mov  byte [map_work+bx],0       ; coin disappears from the working map
        mov  ax,200
        push ax
        call AddScore
        call AddCoin
cp_done:pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  4

; CheckPit : Mario's top below the map bottom (y >= 192) = death by pit
CheckPit:
        push ax
        call HeroBox
        cmp  word [box_t],192
        jl   cpt_done
        mov  word [die_pit],1
        mov  word [die_flag],1
cpt_done:
        pop  ax
        ret

; Hurt : enemy contact (health rules of section 5.7)
Hurt:   cmp  word [h_inv],0
        jne  hu_done                    ; invulnerable: nothing happens
        cmp  word [h_hp],2
        jne  hu_die
        mov  word [h_hp],1              ; Super -> Small, feet stay fixed
        mov  word [h_inv],60            ; 2 seconds of blinking
        ret
hu_die: mov  word [die_flag],1          ; Small Mario dies
hu_done:ret

; =====================================================================
; MODULE 13 (logic) : SCORE
; =====================================================================
; AddScore(points) : 32-bit score with ADD/ADC, clamped to 999999 (000F423Fh)
AddScore:
        push bp
        mov  bp,sp
        push ax
        mov  ax,[bp+4]
        add  [score_lo],ax
        adc  word [score_hi],0
        cmp  word [score_hi],0x0F
        ja   as_clamp
        jb   as_done
        cmp  word [score_lo],0x423F
        jbe  as_done
as_clamp:
        mov  word [score_hi],0x0F
        mov  word [score_lo],0x423F
as_done:pop  ax
        pop  bp
        ret  2

; ChainScore : points of the stomp chain table, then chain counter + 1 (11th stomp = 1-UP)
ChainScore:
        push ax
        push bx
        mov  bx,[h_chain]
        cmp  bx,10
        jae  cs_life
        shl  bx,1
        mov  ax,[chain_pts+bx]
        push ax
        call AddScore
        jmp  cs_inc
cs_life:cmp  word [lives],99
        jae  cs_inc
        inc  word [lives]
cs_inc: inc  word [h_chain]
        pop  bx
        pop  ax
        ret

; =====================================================================
; MODULE 13 : TEXT, NUMBERS, HUD
; =====================================================================
; DrawChar(x, y, ch, colour, scale) : 8x8 ROM font, each lit pixel = scale x scale block
DrawChar:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        push es
        mov  es,[font_seg]
        mov  si,[bp+8]
        mov  cl,3
        shl  si,cl
        add  si,[font_off]              ; si = glyph (8 bytes)
        cmp  word [bp+4],1
        jne  dc_gen
        mov  ax,[bufseg]                ; fast path for scale 1: write pixels directly
        push ds
        mov  ds,ax
        mov  di,[bp+10]
        mov  cl,8
        shl  di,cl
        mov  ax,[bp+10]
        mov  cl,6
        shl  ax,cl
        add  di,ax
        add  di,[bp+12]                 ; di = y * 320 + x
        mov  al,[bp+6]                  ; colour
        mov  dx,8
dcf_row:mov  bl,[es:si]
        inc  si
        mov  cx,8
        push di
dcf_bit:test bl,0x80
        jz   dcf_skip
        mov  [di],al
dcf_skip:
        shl  bl,1
        inc  di
        loop dcf_bit
        pop  di
        add  di,320
        dec  dx
        jnz  dcf_row
        pop  ds
        jmp  dc_exit
dc_gen: xor  dx,dx                      ; general path: glyph row
dc_row: mov  bl,[es:si]
        inc  si
        xor  cx,cx                      ; glyph column
dc_col: test bl,0x80
        jz   dc_next
        mov  al,cl
        mul  byte [bp+4]
        add  ax,[bp+12]
        push ax                         ; x
        mov  al,dl
        mul  byte [bp+4]
        add  ax,[bp+10]
        push ax                         ; y
        push word [bp+4]
        push word [bp+4]
        push word [bp+6]
        call FillRect
dc_next:shl  bl,1
        inc  cx
        cmp  cx,8
        jb   dc_col
        inc  dx
        cmp  dx,8
        jb   dc_row
dc_exit:pop  es
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  10

; DrawString(x, y, str, colour, scale) : zero-terminated string
DrawString:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push si
        mov  si,[bp+8]
        mov  bx,[bp+12]
ds_next:mov  al,[si]
        cmp  al,0
        je   ds_end
        xor  ah,ah
        push bx
        push word [bp+10]
        push ax
        push word [bp+6]
        push word [bp+4]
        call DrawChar
        mov  ax,[bp+4]
        mov  cl,3
        shl  ax,cl
        add  bx,ax                      ; x += 8 * scale
        inc  si
        jmp  ds_next
ds_end: pop  si
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  10

; DrawTextList(ptr) : records x,y,str,colour,scale until x = 0
DrawTextList:
        push bp
        mov  bp,sp
        push si
        mov  si,[bp+4]
dtl_loop:
        cmp  word [si],0
        je   dtl_done
        push word [si]
        push word [si+2]
        push word [si+4]
        push word [si+6]
        push word [si+8]
        call DrawString
        add  si,10
        jmp  dtl_loop
dtl_done:
        pop  si
        pop  bp
        ret  2

; DrawNumber(x, y, lo, hi, digits, colour) : 32-bit number, zero padded.
; Repeated division by 10, remainders pushed on the stack, popped in reverse.
DrawNumber:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push dx
        push si
        push di
        mov  si,[bp+8]                  ; hi word
        mov  di,[bp+10]                 ; lo word
        mov  cx,[bp+6]                  ; digit count
        mov  bx,10
dn_div: mov  ax,si
        xor  dx,dx
        div  bx                         ; high word / 10
        mov  si,ax
        mov  ax,di
        div  bx                         ; (remainder:low) / 10
        mov  di,ax
        push dx                         ; digit
        loop dn_div
        mov  cx,[bp+6]
        mov  bx,[bp+14]                 ; x
dn_draw:pop  ax
        add  ax,'0'
        push bx
        push word [bp+12]
        push ax
        push word [bp+4]
        mov  ax,1
        push ax
        call DrawChar
        add  bx,8
        loop dn_draw
        pop  di
        pop  si
        pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  12

; Num(x, y, value, digits) : DrawNumber for a 16-bit value in white
Num:    push bp
        mov  bp,sp
        push ax
        push word [bp+10]
        push word [bp+8]
        push word [bp+6]
        xor  ax,ax
        push ax
        push word [bp+4]
        mov  ax,15
        push ax
        call DrawNumber
        pop  ax
        pop  bp
        ret  8

; DrawHUD : score, coins, world, time, lives, hearts (top 16 pixel strip)
DrawHUD:
        push ax
        mov  ax,hud_labels
        push ax
        call DrawTextList
        mov  ax,4                       ; score, 6 digits (32 bit)
        push ax
        mov  ax,8
        push ax
        push word [score_lo]
        push word [score_hi]
        mov  ax,6
        push ax
        mov  ax,15
        push ax
        call DrawNumber
        mov  ax,72                      ; coins
        push ax
        mov  ax,8
        push ax
        push word [coins]
        mov  ax,2
        push ax
        call Num
        mov  ax,160                     ; time
        push ax
        mov  ax,8
        push ax
        push word [timeleft]
        mov  ax,3
        push ax
        call Num
        mov  ax,212                     ; lives
        push ax
        mov  ax,8
        push ax
        push word [lives]
        mov  ax,2
        push ax
        call Num
        mov  ax,268                     ; heart 1 is always full
        push ax
        xor  ax,ax
        push ax
        mov  ax,spr_heart_full
        push ax
        xor  ax,ax
        push ax
        mov  ax,16
        push ax
        call DrawSprite
        mov  ax,288                     ; heart 2 depends on HP
        push ax
        xor  ax,ax
        push ax
        mov  ax,spr_heart_empty
        cmp  word [h_hp],2
        jne  hud_h2
        mov  ax,spr_heart_full
hud_h2: push ax
        xor  ax,ax
        push ax
        mov  ax,16
        push ax
        call DrawSprite
        pop  ax
        ret

