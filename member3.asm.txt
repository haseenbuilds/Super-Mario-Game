; =====================================================================
; MODULE 6 : CAMERA AND SCROLLING
; =====================================================================
; UpdateCamera : follow after screen x 160, clamp 0..640, never scroll back, left wall
UpdateCamera:
        push ax
        push bx
        push cx
        call GetHeroX
        mov  cx,ax
        sub  cx,[cam]                   ; screen x
        cmp  cx,160
        jle  uc_wall
        mov  bx,ax
        sub  bx,160                     ; wanted camera
        cmp  bx,640
        jle  uc_max
        mov  bx,640
uc_max: cmp  bx,[cam]
        jle  uc_wall                    ; camera never decreases
        mov  [cam],bx
uc_wall:call GetHeroX
        cmp  ax,[cam]
        jge  uc_done
        mov  ax,[cam]                   ; invisible wall at the left screen edge
        push ax
        call SetHeroX
        mov  word [hvx],0
uc_done:pop  cx
        pop  bx
        pop  ax
        ret

; =====================================================================
; MODULE 12 : BLOCKS, COINS AND POWER-UPS
; =====================================================================
; HitBlock(col, row) : head hit from below on the working map
HitBlock:
        push bp
        mov  bp,sp
        push ax
        push bx
        push cx
        push dx
        mov  al,[bp+4]                  ; row
        mov  dl,60
        mul  dl
        add  ax,[bp+6]                  ; + column
        mov  bx,ax
        mov  al,[map_work+bx]
        cmp  al,2
        je   hb_brick
        cmp  al,3
        je   hb_coin
        cmp  al,4
        je   hb_mush
        jmp  hb_done
hb_brick:
        cmp  word [h_hp],2
        jne  hb_done                    ; Small Mario only bumps
        mov  byte [map_work+bx],0       ; brick destroyed
        mov  ax,50
        push ax
        call AddScore
        jmp  hb_done
hb_coin:mov  byte [map_work+bx],5       ; becomes an empty block
        mov  ax,200
        push ax
        call AddScore
        call AddCoin
        mov  ax,[bp+6]
        mov  cl,4
        shl  ax,cl
        mov  [pop_x],ax
        mov  ax,[bp+4]
        shl  ax,cl
        sub  ax,16
        mov  [pop_y],ax
        mov  word [pop_timer],12        ; little coin animation
        jmp  hb_done
hb_mush:mov  byte [map_work+bx],5
        push word [bp+6]
        push word [bp+4]
        call SpawnMushroom
hb_done:pop  dx
        pop  cx
        pop  bx
        pop  ax
        pop  bp
        ret  4

; SpawnMushroom(col, row) : put a mushroom on top of the block
SpawnMushroom:
        push bp
        mov  bp,sp
        push ax
        push cx
        push si
        mov  si,enemies
sm_find:cmp  word [si],0
        je   sm_got
        add  si,16
        cmp  si,enemies_end
        jb   sm_find
        jmp  sm_done                    ; no free record
sm_got: mov  word [si],6                ; state 6 = mushroom
        mov  word [si+2],1
        mov  ax,[bp+6]
        mov  cl,4
        shl  ax,cl                      ; x = column * 16
        mov  cx,ax
        mov  ax,si
        add  ax,4
        push ax
        push cx
        call SetFixed
        mov  ax,[bp+4]
        mov  cl,4
        shl  ax,cl
        mov  [si+8],ax                  ; feet y = top of the block
        mov  ax,[c_mush]
        mov  [si+10],ax
        mov  word [si+12],0
sm_done:pop  si
        pop  cx
        pop  ax
        pop  bp
        ret  4

; AddCoin : coins + 1, at 100 coins -> +1 life (max 99) and coins = 0
AddCoin:inc  word [coins]
        cmp  word [coins],100
        jb   ac_done
        mov  word [coins],0
        cmp  word [lives],99
        jae  ac_done
        inc  word [lives]
ac_done:ret

; =====================================================================
; MODULE 11 : ENEMIES AND SHELLS  (records of 16 bytes, see enemy table)
; record: +0 state +2 active +4 x_lo +6 x_hi +8 y_feet +10 vx +12 timer +14 spare
; =====================================================================
; UpdateEnemies : step 4 - walk through the table and update every record
UpdateEnemies:
        push si
        mov  si,enemies
ue_loop:cmp  word [si],0
        je   ue_next
        push si
        call UpdateOneEnemy
ue_next:add  si,16
        cmp  si,enemies_end
        jb   ue_loop
        pop  si
        ret

; UpdateOneEnemy(ptr) : activation, removal, timers, movement, gravity
UpdateOneEnemy:
        push bp
        mov  bp,sp
        push ax
        push dx
        push si
        mov  si,[bp+4]
        mov  al,[si+5]
        mov  ah,[si+6]
        mov  dx,ax                      ; dx = x in pixels
        cmp  word [si+2],0
        jne  uo_active
        mov  ax,dx
        sub  ax,[cam]
        cmp  ax,336                     ; starts walking one tile before the screen edge
        jl   uo_wake
        jmp  uo_done
uo_wake:        mov  word [si+2],1
uo_active:
        mov  ax,[cam]
        sub  ax,32
        cmp  dx,ax
        jl   uo_remove                  ; far left of the camera
        cmp  word [si+8],208
        jge  uo_remove                  ; fell below the map
        cmp  word [si+12],0
        je   uo_state
        dec  word [si+12]               ; flat timer / kick grace timer
        cmp  word [si],2
        jne  uo_state
        cmp  word [si+12],0
        je   uo_remove                  ; flat Goomba finished
uo_state:
        cmp  word [si],2
        je   uo_done                    ; flat Goomba does not move
        cmp  word [si],4
        je   uo_grav                    ; still shell only falls
        mov  ax,si
        add  ax,4
        push ax
        push word [si+10]
        call AddFixed                   ; x += speed
        push si
        call EntityTurnCheck
uo_grav:push si
        call EntityGravity
        jmp  uo_done
uo_remove:
        mov  word [si],0
uo_done:pop  si
        pop  dx
        pop  ax
        pop  bp
        ret  2

; EntityTurnCheck(ptr) : wall ahead (all) or platform edge (Koopa) -> undo move + turn
EntityTurnCheck:
        push bp
        mov  bp,sp
        push ax
        push bx
        push dx
        push si
        mov  si,[bp+4]
        mov  al,[si+5]
        mov  ah,[si+6]
        mov  bx,ax                      ; leading edge x
        cmp  word [si+10],0
        jle  et_test
        add  bx,15                      ; moving right: right side
et_test:mov  dx,[si+8]
        sub  dx,8                       ; middle of the body
        push bx
        push dx
        call SolidAt
        cmp  ax,0
        jne  et_turn
        cmp  word [si],3
        jne  et_done
        mov  dx,[si+8]
        inc  dx                         ; one pixel below the feet
        push bx
        push dx
        call SolidAt
        cmp  ax,0
        jne  et_done                    ; floor continues
et_turn:mov  ax,[si+10]
        not  ax
        inc  ax                         ; vx = -vx
        mov  [si+10],ax
        mov  bx,si
        add  bx,4
        push bx
        push ax
        call AddFixed                   ; undo the step by moving with the new speed
et_done:pop  si
        pop  dx
        pop  bx
        pop  ax
        pop  bp
        ret  2

; EntityGravity(ptr) : fall 2 pixels per frame while no floor under the centre
EntityGravity:
        push bp
        mov  bp,sp
        push ax
        push dx
        push si
        mov  si,[bp+4]
        mov  al,[si+5]
        mov  ah,[si+6]
        add  ax,8
        mov  dx,[si+8]
        push ax
        push dx
        call SolidAt
        cmp  ax,0
        jne  eg_done
        add  word [si+8],2
eg_done:pop  si
        pop  dx
        pop  ax
        pop  bp
        ret  2

; EnemyInteract : shells kill other enemies (+500), walkers bump and turn
EnemyInteract:
        push si
        push di
        mov  si,enemies
ei_outer:
        cmp  word [si],0
        je   ei_nexti
        mov  di,si
        add  di,16
ei_inner:
        cmp  di,enemies_end
        jae  ei_nexti
        cmp  word [di],0
        je   ei_nextj
        push si
        push di
        call EnemyPair
ei_nextj:
        add  di,16
        jmp  ei_inner
ei_nexti:
        add  si,16
        cmp  si,enemies_end
        jb   ei_outer
        pop  di
        pop  si
        ret

; EnemyPair(a, b) : interaction of two records
EnemyPair:
        push bp
        mov  bp,sp
        push ax
        push si
        push di
        mov  si,[bp+6]
        mov  di,[bp+4]
        cmp  word [si+2],0
        je   ep_exit
        cmp  word [di+2],0
        je   ep_exit
        cmp  word [si],2
        je   ep_exit
        cmp  word [si],6
        je   ep_exit
        cmp  word [di],2
        je   ep_exit
        cmp  word [di],6
        je   ep_exit
        jmp  ep_go
ep_exit:jmp  ep_done
ep_go:  mov  al,[si+5]
        mov  ah,[si+6]
        push ax                         ; x1
        mov  ax,[si+8]
        sub  ax,16
        push ax                         ; y1
        mov  ax,16
        push ax
        push ax                         ; w1, h1
        mov  al,[di+5]
        mov  ah,[di+6]
        push ax                         ; x2
        mov  ax,[di+8]
        sub  ax,16
        push ax                         ; y2
        mov  ax,16
        push ax
        push ax                         ; w2, h2
        call RectOverlap
        cmp  ax,0
        je   ep_done
        cmp  word [si],5
        jne  ep_second
        cmp  word [di],5
        je   ep_done                    ; two sliding shells ignore each other
        mov  word [di],0                ; sliding shell removes the other enemy
        mov  ax,500
        push ax
        call AddScore
        jmp  ep_done
ep_second:
        cmp  word [di],5
        jne  ep_bump
        mov  word [si],0
        mov  ax,500
        push ax
        call AddScore
        jmp  ep_done
ep_bump:push si
        call ReverseEnemy
        push di
        call ReverseEnemy
ep_done:pop  di
        pop  si
        pop  ax
        pop  bp
        ret  4

; ReverseEnemy(ptr) : turn a walking Goomba / Koopa around
ReverseEnemy:
        push bp
        mov  bp,sp
        push ax
        push si
        mov  si,[bp+4]
        cmp  word [si],1
        je   re_do
        cmp  word [si],3
        jne  re_done
re_do:  mov  ax,[si+10]
        not  ax
        inc  ax
        mov  [si+10],ax
re_done:pop  si
        pop  ax
        pop  bp
        ret  2

; ResolveHeroEntities : step 5 - Mario against every active record
ResolveHeroEntities:
        push si
        mov  si,enemies
rhe_loop:
        cmp  word [si],0
        je   rhe_next
        cmp  word [si+2],0
        je   rhe_next
        push si
        call HeroVsEntity
rhe_next:
        add  si,16
        cmp  si,enemies_end
        jb   rhe_loop
        pop  si
        ret

; HeroVsEntity(ptr) : stomp, kick, hurt or collect
HeroVsEntity:
        push bp
        mov  bp,sp
        push ax
        push si
        mov  si,[bp+4]
        mov  ax,[si]
        cmp  ax,2
        je   hv_skip                    ; flat Goomba is harmless
        cmp  ax,4
        jb   hv_scan
        cmp  ax,5
        ja   hv_scan
        cmp  word [si+12],0
        jne  hv_skip                    ; shell ignores Mario during its grace time
        jmp  hv_scan
hv_skip:jmp  hv_done
hv_scan:mov  al,[si+5]
        mov  ah,[si+6]
        mov  [ent_x],ax
        mov  ax,[si+8]
        mov  [ent_y],ax
        call HeroBox
        mov  ax,[box_l]
        push ax                         ; x1
        mov  ax,[box_t]
        push ax                         ; y1
        mov  ax,12
        push ax                         ; w1
        call HeroHeight
        push ax                         ; h1
        mov  ax,[ent_x]
        push ax                         ; x2
        mov  ax,[ent_y]
        sub  ax,16
        push ax                         ; y2
        mov  ax,16
        push ax
        push ax                         ; w2, h2
        call RectOverlap
        cmp  ax,0
        jne  hv_react
        jmp  hv_done
hv_react:
        push si
        call EntityReact
hv_done:pop  si
        pop  ax
        pop  bp
        ret  2

; EntityReact(ptr) : Mario overlaps the record - mushroom, stomp, kick or hurt
EntityReact:
        push bp
        mov  bp,sp
        push ax
        push si
        mov  si,[bp+4]
        cmp  word [si],6
        je   er_mush
        cmp  word [hvy],0
        jle  er_side                    ; Mario is not moving down
        mov  ax,[si+8]
        sub  ax,8                       ; upper half of the enemy
        cmp  [h_prevfeet],ax
        jg   er_side                    ; feet were not above it last frame
        push si
        call StompEntity
        jmp  er_done
er_side:cmp  word [stomped],0
        jne  er_done                    ; just bounced: no damage from a second enemy
        cmp  word [si],4
        je   er_kick
        call Hurt
        jmp  er_done
er_kick:push si
        call KickShell
        jmp  er_done
er_mush:mov  word [si],0                ; mushroom collected
        mov  ax,1000
        push ax
        call AddScore
        mov  word [h_hp],2              ; Small -> Super (stays 2 if already Super)
er_done:pop  si
        pop  ax
        pop  bp
        ret  2

; StompEntity(ptr) : Mario lands on an enemy
StompEntity:
        push bp
        mov  bp,sp
        push ax
        push si
        mov  si,[bp+4]
        mov  word [stomped],1
        mov  ax,[si]
        cmp  ax,4
        je   se_kick
        cmp  ax,1
        je   se_goomba
        mov  word [si],4                ; Koopa or sliding shell -> still shell
        mov  word [si+10],0
        mov  word [si+12],8
        call ChainScore
        jmp  se_bounce
se_goomba:
        mov  word [si],2                ; flattened
        mov  word [si+10],0
        mov  word [si+12],30            ; about 1 second
        call ChainScore
        jmp  se_bounce
se_kick:push si
        call KickShell
se_bounce:
        mov  ax,[c_bounce]
        cmp  byte [keys+0x39],0
        je   se_set
        mov  ax,[c_bounce2]             ; Space held = higher bounce
se_set: mov  [hvy],ax
        mov  word [h_ground],0
        pop  si
        pop  ax
        pop  bp
        ret  2

; KickShell(ptr) : still shell slides away from Mario, +400
KickShell:
        push bp
        mov  bp,sp
        push ax
        push bx
        push si
        mov  si,[bp+4]
        call GetHeroX
        mov  bl,[si+5]
        mov  bh,[si+6]
        mov  word [si],5
        mov  word [si+12],8             ; kick grace
        cmp  ax,bx
        jl   ks_right
        mov  ax,[c_shell_n]
        jmp  ks_set
ks_right:
        mov  ax,[c_shell]
ks_set: mov  [si+10],ax
        mov  ax,400
        push ax
        call AddScore
        pop  si
        pop  bx
        pop  ax
        pop  bp
        ret  2

; =====================================================================
; MODULE 14 : GAME STATES, SCREENS AND MENUS
; =====================================================================
; st_playing : the frame order of section 5.13
st_playing:
        mov  ax,0x19                    ; P = pause
        push ax
        call TestHit
        cmp  ax,0
        je   stp_esc
        mov  ax,2
        push ax
        call SetState
        ret
stp_esc:mov  ax,0x01                    ; Esc = back to title
        push ax
        call TestHit
        cmp  ax,0
        je   stp_run
        xor  ax,ax
        push ax
        call SetState
        ret
stp_run:call DebugKeys
        inc  word [anim]
        call UpdateHero                 ; step 3
        call UpdateEnemies              ; step 4
        call EnemyInteract
        call ResolveHeroEntities        ; step 5
        call CollectTiles
        call CountClock                 ; step 6
        call CheckPit                   ; step 7
        cmp  word [die_flag],0
        je   stp_flag
        call StartDeath
        ret
stp_flag:
        cmp  word [flag_hit],0
        je   stp_draw
        call StartWin
        ret
stp_draw:
        call UpdateCamera               ; step 8
        call RenderGame                 ; steps 9, 10
        ret

; DebugKeys (listed in the README): F1 time=5, F2 coins=99, F3 Super Mario
DebugKeys:
        push ax
        mov  ax,0x3B
        push ax
        call TestHit
        cmp  ax,0
        je   dk_2
        mov  word [timeleft],5
dk_2:   mov  ax,0x3C
        push ax
        call TestHit
        cmp  ax,0
        je   dk_3
        mov  word [coins],99
dk_3:   mov  ax,0x3D
        push ax
        call TestHit
        cmp  ax,0
        je   dk_done
        mov  word [h_hp],2
dk_done:pop  ax
        ret

; CountClock : game seconds from the timer ISR, invulnerability and coin pop timers
CountClock:
        push ax
cc_loop:cmp  word [secs],0
        je   cc_inv
        cli
        dec  word [secs]
        sti
        dec  word [timeleft]
        jnz  cc_loop
        mov  word [die_flag],1          ; clock reached 0
        mov  word [secs],0
cc_inv: cmp  word [h_inv],0
        je   cc_pop
        dec  word [h_inv]
cc_pop: cmp  word [pop_timer],0
        je   cc_done
        dec  word [pop_timer]
cc_done:pop  ax
        ret

; st_paused : picture stays, only the PAUSED box is drawn
st_paused:
        mov  ax,0x19
        push ax
        call TestHit
        cmp  ax,0
        je   stpa_esc
        mov  ax,1
        push ax
        call SetState
        ret
stpa_esc:
        mov  ax,0x01
        push ax
        call TestHit
        cmp  ax,0
        je   stpa_draw
        xor  ax,ax
        push ax
        call SetState
        ret
stpa_draw:
        mov  ax,100
        push ax
        mov  ax,84
        push ax
        mov  ax,120
        push ax
        mov  ax,36
        push ax
        xor  ax,ax
        push ax
        call FillRect
        mov  ax,112
        push ax
        mov  ax,94
        push ax
        mov  ax,s_paused
        push ax
        mov  ax,14
        push ax
        mov  ax,2
        push ax
        call DrawString
        call Present
        ret

; st_title : menu with Up / Down / Enter / Esc
st_title:
        mov  ax,0x48                    ; Up
        push ax
        call TestHit
        cmp  ax,0
        je   stt_down
        mov  word [menu_sel],0
stt_down:
        mov  ax,0x50                    ; Down
        push ax
        call TestHit
        cmp  ax,0
        je   stt_enter
        mov  word [menu_sel],1
stt_enter:
        mov  ax,0x1C
        push ax
        call TestHit
        cmp  ax,0
        je   stt_esc
        cmp  word [menu_sel],0
        jne  stt_quit
        call NewGame
        mov  ax,1
        push ax
        call SetState                   ; START GAME
        ret
stt_quit:
        mov  ax,8
        push ax
        call SetState                   ; EXIT
        ret
stt_esc:mov  ax,0x01
        push ax
        call TestHit
        cmp  ax,0
        je   stt_draw
        mov  ax,8
        push ax
        call SetState
        ret
stt_draw:
        call DrawTitleScreen
        call Present
        ret

; DrawTitleScreen : panel, texts, menu arrow, and a strip showing the 16 custom colours
DrawTitleScreen:
        push ax
        push bx
        push cx
        call ClearFrame
        mov  ax,title_rects
        push ax
        call DrawRectList
        mov  ax,title_texts
        push ax
        call DrawTextList
        mov  ax,64                      ; arrow next to the selected entry
        push ax
        mov  ax,118
        cmp  word [menu_sel],0
        je   dts_arrow
        mov  ax,142
dts_arrow:
        push ax
        mov  ax,s_arrow
        push ax
        mov  ax,14
        push ax
        mov  ax,2
        push ax
        call DrawString
        mov  cx,24                      ; colour test strip: x position
        mov  bx,16                      ; colour number
dts_sw: push cx
        mov  ax,180
        push ax
        mov  ax,16
        push ax
        mov  ax,10
        push ax
        push bx
        call FillRect
        add  cx,17
        inc  bx
        cmp  bx,32
        jb   dts_sw
        pop  cx
        pop  bx
        pop  ax
        ret

; st_dying : step 1-2 of section 5.8 - death animation, no collisions
st_dying:
        mov  ax,hy_lo
        push ax
        push word [hvy]
        call AddFixed
        mov  ax,[hvy]
        add  ax,[c_grav]
        add  ax,[c_grav]                ; faster fall in the animation
        mov  [hvy],ax
        mov  word [h_ground],0          ; jumping pose
        call RenderGame
        dec  word [phase_timer]
        jnz  sdy_ret
        dec  word [lives]
        cmp  word [lives],0
        jne  sdy_lost
        mov  ax,7                       ; no lives left: GAME OVER
        push ax
        call SetState
        ret
sdy_lost:
        mov  ax,4                       ; LIFE LOST screen for 2 seconds
        push ax
        call SetState
        mov  word [phase_timer],60
sdy_ret:ret

; st_lifelost : world name, Mario icon and lives left, then restart the level
st_lifelost:
        call BlackScreen
        mov  ax,lost_texts
        push ax
        call DrawTextList
        mov  ax,128
        push ax
        mov  ax,96
        push ax
        mov  ax,spr_small_stand
        push ax
        xor  ax,ax
        push ax
        mov  ax,16
        push ax
        call DrawSprite
        mov  ax,180
        push ax
        mov  ax,104
        push ax
        push word [lives]
        mov  ax,2
        push ax
        call Num
        call Present
        dec  word [phase_timer]
        jnz  stl_ret
        call ResetLevel
        mov  ax,1
        push ax
        call SetState
stl_ret:ret

; BlackScreen : whole frame buffer black
BlackScreen:
        push ax
        call ClearFrame
        xor  ax,ax
        push ax
        push ax
        mov  ax,320
        push ax
        mov  ax,200
        push ax
        xor  ax,ax
        push ax
        call FillRect
        pop  ax
        ret

; st_gameover : final score, Enter returns to the title
st_gameover:
        mov  ax,0x1C
        push ax
        call TestHit
        cmp  ax,0
        je   sgo_draw
        xor  ax,ax
        push ax
        call SetState
        ret
sgo_draw:
        call BlackScreen
        mov  ax,over_texts
        push ax
        call DrawTextList
        mov  ax,136
        push ax
        mov  ax,114
        push ax
        push word [score_lo]
        push word [score_hi]
        mov  ax,6
        push ax
        mov  ax,14
        push ax
        call DrawNumber
        call Present
        ret

; st_complete : Level Complete screen, time bonus (time x 50) added once
st_complete:
        cmp  word [bonus_done],0
        jne  sco_input
        mov  ax,[timeleft]
        mov  bx,50
        mul  bx                         ; ax = time * 50 (max 15000)
        push ax
        call AddScore
        mov  word [bonus_done],1
sco_input:
        mov  ax,0x1C
        push ax
        call TestHit
        cmp  ax,0
        je   sco_draw
        xor  ax,ax
        push ax
        call SetState
        ret
sco_draw:
        call BlackScreen
        mov  ax,done_texts
        push ax
        call DrawTextList
        mov  ax,160
        push ax
        mov  ax,90
        push ax
        push word [score_lo]
        push word [score_hi]
        mov  ax,6
        push ax
        mov  ax,14
        push ax
        call DrawNumber
        mov  ax,160
        push ax
        mov  ax,106
        push ax
        push word [coins]
        mov  ax,2
        push ax
        call Num
        mov  ax,176
        push ax
        mov  ax,122
        push ax
        push word [timeleft]
        mov  ax,3
        push ax
        call Num
        call Present
        ret

; =====================================================================
; MODULE 15 : WIN, LOSE, RESTART
; =====================================================================
; StartDeath : DYING state; hop up unless Mario fell into a pit
StartDeath:
        push ax
        mov  ax,3
        push ax
        call SetState
        mov  word [phase_timer],45      ; about 1.5 seconds
        mov  word [hvx],0
        mov  word [hvy],0
        cmp  word [die_pit],0
        jne  sd_done
        mov  ax,[c_dhop]
        mov  [hvy],ax                   ; hop about 48 pixels
sd_done:pop  ax
        ret

; StartWin : points for the contact height, snap to the pole, start the win sequence
StartWin:
        push ax
        push bx
        push cx
        call GetHeroY
        dec  ax
        mov  cl,4
        shr  ax,cl                      ; map row of Mario's feet
        cmp  ax,11
        jbe  sw_row
        mov  ax,11
sw_row: shl  ax,1
        mov  bx,ax
        mov  ax,[flag_pts+bx]
        push ax
        call AddScore
        mov  ax,896                     ; pole column 56 * 16
        push ax
        call SetHeroX
        mov  word [hvx],0
        mov  word [hvy],0
        mov  word [h_ground],0
        mov  word [h_face],0
        mov  word [win_phase],0
        mov  word [bonus_done],0
        mov  ax,5
        push ax
        call SetState
        pop  cx
        pop  bx
        pop  ax
        ret

; st_win : slide down the pole (about 1 s), walk away (about 1 s), then LEVEL COMPLETE
st_win: cmp  word [win_phase],0
        jne  sw_walk
        call GetHeroY
        add  ax,2
        cmp  ax,144                     ; base block top
        jl   swn_set
        mov  ax,144
        mov  word [win_phase],1
        mov  word [phase_timer],30
swn_set:push ax
        call SetHeroY
        jmp  swn_draw
sw_walk:call GetHeroX
        inc  ax
        push ax
        call SetHeroX
        mov  word [h_ground],1
        mov  word [hvx],1
        dec  word [phase_timer]
        jnz  swn_draw
        mov  word [h_hidden],1          ; reaches the castle door
        mov  ax,6
        push ax
        call SetState
        ret
swn_draw:
        call RenderGame
        ret

; ResetLevel : map, enemies, clock, camera, hero (score/coins/lives are kept)
ResetLevel:
        push ax
        push cx
        push si
        push di
        push es
        call ResetMap
        push ds
        pop  es
        cld
        mov  si,enemy_init
        mov  di,enemies
        mov  cx,160
        rep  movsb                      ; enemies, shells, mushrooms back to start
        mov  word [timeleft],300
        mov  word [secs],0
        mov  word [cam],0
        mov  word [hx_lo],0x2000        ; x = 32
        mov  word [hx_hi],0
        mov  word [hy_lo],0xA000        ; feet = 160
        mov  word [hy_hi],0
        mov  word [hvx],0
        mov  word [hvy],0
        mov  word [h_ground],0
        mov  word [h_hp],1              ; always Small after a death
        mov  word [h_inv],0
        mov  word [h_chain],0
        mov  word [h_face],0
        mov  word [h_prevfeet],160
        mov  word [h_hidden],0
        mov  word [die_flag],0
        mov  word [die_pit],0
        mov  word [flag_hit],0
        mov  word [pop_timer],0
        mov  word [win_phase],0
        mov  word [bonus_done],0
        pop  es
        pop  di
        pop  si
        pop  cx
        pop  ax
        ret

; NewGame : score 0, coins 0, lives 3, then a fresh level
NewGame:mov  word [score_lo],0
        mov  word [score_hi],0
        mov  word [coins],0
        mov  word [lives],3
        call ResetLevel
        ret
