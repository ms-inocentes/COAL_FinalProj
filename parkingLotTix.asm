TITLE Parking Lot Ticketing and Fee Calculator
.model small
.stack 0100h

.data
    max_slots equ 10

    ; Parallel arrays for slots 1-10
    ticket_ids dw 10 dup(0) ; 0 means vacant
    plate_strs db 120 dup('$') ; 10 slots x 12 bytes
    veh_type db 10 dup(0) ; 1=Moto, 2=Sedan, 3=SUV
    entry_hour db 10 dup(0) ; 0-23 format
    hourly_rates dw 30, 50, 80

    ; Counters
    occupied_slots db 0
    total_served db 0
    count_moto db 0
    count_sedan db 0
    count_suv db 0
    total_revenue dw 0

    ; Temp Variables
    temp_ticket dw 0
    temp_type db 0
    temp_hour db 0
    slot_idx dw 0

    ; Menu and Messages
    menu_hdr db 10, 13, 10, 13, '=== 8086 PARKING TICKETING & FEE SYSTEM ===$'
    menu_1 db 10, 13, '[1] Log Vehicle Entry (Issue Ticket)$'
    menu_2 db 10, 13, '[2] Process Vehicle Exit & Fee Checkout$'
    menu_3 db 10, 13, '[3] View Live Parking Slot Map$'
    menu_4 db 10, 13, '[4] Search Parked Vehicle by Ticket ID$'
    menu_5 db 10, 13, '[5] View Daily Parking Summary$'
    menu_6 db 10, 13, '[6] Exit Program$'
    prompt_choice db 10, 13, 'Enter Choice: $'

    prompt_ticketID db 10, 13, 'Enter Ticket ID (1001-9999): $'
    prompt_plateNum db 10, 13, 'Enter Plate Number (Max 11 chars): $'
    prompt_type db 10, 13, 'Select Vehicle Type [1-Moto, 2-Sedan, 3-SUV]: $'
    prompt_hour db 10, 13, 'Enter Entry Hour (0-23): $'

    msg_ok_1 db 10, 13, '[OK] Ticket $'
    msg_ok_2 db ' issued. Assigned to Slot $'
    msg_dot db '.$'

    err_full db 10, 13, '[ERROR] Parking lot is full (10/10 slots occupied).$'
    err_choice db 10, 13, '[ERROR] Invalid menu choice!$'
    err_ticketID db 10, 13, '[ERROR] Ticket ID must be 1001-9999!$'
    err_duplicate db 10, 13, '[ERROR] Duplicate active Ticket ID!$'
    err_type db 10, 13, '[ERROR] Invalid type! Enter 1, 2, or 3.$'
    err_hour db 10, 13, '[ERROR] Invalid hour! Enter 0-23.$'
    msg_stub db 10, 13, '[INFO] Feature coming in next step.$'

    ; Req #2: Exit & Fee Calculation
    surcharge_amt equ 150
    temp_exit db 0
    temp_hours dw 0
    temp_base dw 0
    temp_surcharge dw 0
    temp_total dw 0
    is_overnight db 0

    hdr_exit db 10, 13, 10, 13, '--- PROCESS VEHICLE EXIT & CHECKOUT ---$'
    prompt_exit_tkt db 10, 13, 'Enter Active Ticket ID: $'
    prompt_exit_hr db 10, 13, 'Enter Exit Hour (0-23): $'
    err_not_found db 10, 13, '[ERROR] Ticket ID not found in active slots!$'

    rcpt_hdr db 10, 13, 10, 13, '=== PARKING CHECKOUT RECEIPT ===$'
    rcpt_slot db 10, 13, 'Slot Number      : Slot $'
    rcpt_tkt db 10, 13, 'Ticket ID        : $'
    rcpt_plate db 10, 13, 'Plate Number     : $'
    rcpt_type db 10, 13, 'Vehicle Type     : $'
    rcpt_hrs db 10, 13, 'Elapsed Hours    : $'
    rcpt_hrs_unit db ' hr(s)$'
    rcpt_base db 10, 13, 'Base Fee         : $'
    rcpt_sur db 10, 13, 'Surcharge        : $'
    rcpt_total db 10, 13, 'Total Fee Payable: $'
    rcpt_done db 10, 13, '[OK] Slot vacated and revenue updated.$'

    lbl_moto db 'Motorcycle (30/hr)$'
    lbl_sedan db 'Sedan/Car (50/hr)$'
    lbl_suv db 'SUV/Van (80/hr)$'

.code
    mov ax, 03h
    int 10h

    mov ax, @data
    mov ds, ax

main_menu:
    lea dx, menu_hdr
    mov ah, 09
    int 21h
    
    lea dx, menu_1
    mov ah, 09
    int 21h
    
    lea dx, menu_2
    mov ah, 09
    int 21h
    
    lea dx, menu_3
    mov ah, 09
    int 21h
    
    lea dx, menu_4
    mov ah, 09
    int 21h
    
    lea dx, menu_5
    mov ah, 09
    int 21h
    
    lea dx, menu_6
    mov ah, 09
    int 21h
    
    lea dx, prompt_choice
    mov ah, 09
    int 21h

    mov ah, 01
    int 21h

   cmp al, '1'
    je do_entry
    cmp al, '2'
    je do_exit
    cmp al, '3'
    je do_stub
    cmp al, '4'
    je do_stub
    cmp al, '5'
    je do_stub
    cmp al, '6'
    je exit_prog

    lea dx, err_choice
    mov ah, 09
    int 21h
    jmp main_menu

do_stub:
    lea dx, msg_stub
    mov ah, 09
    int 21h
    jmp main_menu

do_entry:
    call log_vehicle_entry
    jmp main_menu

do_exit:
    call process_vehicle_exit
    jmp main_menu

exit_prog:
    mov ah, 4ch
    int 21h

log_vehicle_entry proc
    ; Check if full
    cmp occupied_slots, max_slots
    jb find_empty_slot

    lea dx, err_full
    mov ah, 09
    int 21h
    ret

find_empty_slot:
    mov si, 0 ; Byte offset
    mov cx, 0 ; Slot index
scan_loop:
    cmp ticket_ids[si], 0
    je slot_found
    add si, 2
    inc cx
    cmp cx, max_slots
    jb scan_loop

    lea dx, err_full
    mov ah, 09
    int 21h
    ret

slot_found:
    mov slot_idx, cx

get_ticket:
    lea dx, prompt_ticketID
    mov ah, 09
    int 21h

    call read_uint16
    jc bad_ticket

    cmp ax, 1001
    jb bad_ticket
    cmp ax, 9999
    ja bad_ticket

    mov temp_ticket, ax

    ; Check duplicate ticket ID
    mov si, 0
    mov cx, max_slots
duplicate_check:
    cmp ticket_ids[si], ax
    je duplicate_ticket
    add si, 2
    loop duplicate_check
    jmp get_plate

bad_ticket:
    lea dx, err_ticketID
    mov ah, 09
    int 21h
    jmp get_ticket

duplicate_ticket:
    lea dx, err_duplicate
    mov ah, 09
    int 21h
    jmp get_ticket

get_plate:
    lea dx, prompt_plateNum
    mov ah, 09
    int 21h

    ; Offset = slot_idx * 12
    mov ax, slot_idx
    mov bx, 12
    mul bx
    mov di, ax

    ; Clear old plate with '$'
    push di
    mov cx, 12
clear_buffer:
    mov plate_strs[di], '$'
    inc di
    loop clear_buffer
    pop di

    mov cx, 0 ; Character count
read_plate_loop:
    mov ah, 01
    int 21h
    cmp al, 13 ; Enter key
    je get_type
    cmp cx, 11
    jae read_plate_loop

    mov plate_strs[di], al
    inc di
    inc cx
    jmp read_plate_loop

get_type:
    lea dx, prompt_type
    mov ah, 09
    int 21h

    mov ah, 01
    int 21h
    cmp al, '1'
    jb bad_type
    cmp al, '3'
    ja bad_type

    sub al, 48
    mov temp_type, al
    jmp get_hour

bad_type:
    lea dx, err_type
    mov ah, 09
    int 21h
    jmp get_type

get_hour:
    lea dx, prompt_hour
    mov ah, 09
    int 21h

    call read_uint16
    jc bad_hour
    cmp ax, 23
    ja bad_hour

    mov temp_hour, al
    jmp save_record

bad_hour:
    lea dx, err_hour
    mov ah, 09
    int 21h
    jmp get_hour

save_record:
    mov si, slot_idx
    mov al, temp_type
    mov veh_type[si], al
    mov al, temp_hour
    mov entry_hour[si], al

    shl si, 1 ; Multiply by 2 for word array
    mov ax, temp_ticket
    mov ticket_ids[si], ax

    inc occupied_slots
    inc total_served

    cmp temp_type, 1
    je inc_moto
    cmp temp_type, 2
    je inc_sedan
    inc count_suv
    jmp show_ok
inc_moto:
    inc count_moto
    jmp show_ok
inc_sedan:
    inc count_sedan

show_ok:
    lea dx, msg_ok_1
    mov ah, 09
    int 21h

    mov ax, temp_ticket
    call print_uint16

    lea dx, msg_ok_2
    mov ah, 09
    int 21h

    mov ax, slot_idx
    inc ax ; Convert to 1-10
    call print_uint16

    lea dx, msg_dot
    mov ah, 09
    int 21h
    ret
log_vehicle_entry endp

; -----------------------------------------------------------------------------
; REQ #2: PROCESS VEHICLE EXIT & FEE CALCULATION
; -----------------------------------------------------------------------------
process_vehicle_exit proc
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    lea dx, hdr_exit
    mov ah, 09
    int 21h

    ; Prompt for active Ticket ID
    lea dx, prompt_exit_tkt
    mov ah, 09
    int 21h

    call read_uint16
    jc exit_tkt_not_found
    cmp ax, 0
    je exit_tkt_not_found

    mov temp_ticket, ax

    ; Search ticket_ids[0..9] for matching active Ticket ID
    mov si, 0               ; Byte offset (idx * 2)
    mov cx, 0               ; Slot index (0..9)
exit_search_loop:
    cmp ticket_ids[si], ax
    je exit_tkt_found
    add si, 2
    inc cx
    cmp cx, max_slots
    jb exit_search_loop

exit_tkt_not_found:
    lea dx, err_not_found
    mov ah, 09
    int 21h
    jmp exit_proc_done

exit_tkt_found:
    mov slot_idx, cx        ; Save slot index (0..9)

    ; Snapshot vehicle type and entry hour
    mov si, slot_idx
    mov al, veh_type[si]
    mov temp_type, al
    mov al, entry_hour[si]
    mov temp_hour, al

    ; Prompt & validate Exit Hour (0-23)
get_exit_hour:
    lea dx, prompt_exit_hr
    mov ah, 09
    int 21h

    call read_uint16
    jc bad_exit_hour
    cmp ax, 23
    ja bad_exit_hour
    mov temp_exit, al
    jmp calc_elapsed

bad_exit_hour:
    lea dx, err_hour
    mov ah, 09
    int 21h
    jmp get_exit_hour

    ; Compute Elapsed Parking Hours (16-bit SUB, ADD, CMP)
calc_elapsed:
    mov is_overnight, 0
    mov ah, 0
    mov al, temp_exit       ; AX = Exit Hour
    mov bh, 0
    mov bl, temp_hour       ; BX = Entry Hour

    cmp ax, bx
    jb calc_overnight

    ; Same-day: Hours = Exit - Entry (minimum 1 hour)
    sub ax, bx
    cmp ax, 0
    jne store_elapsed
    mov ax, 1
    jmp store_elapsed

calc_overnight:
    ; Overnight: Hours = (24 - Entry) + Exit
    mov is_overnight, 1
    mov cx, 24
    sub cx, bx              ; CX = 24 - Entry
    add ax, cx              ; AX = (24 - Entry) + Exit

store_elapsed:
    mov temp_hours, ax

    ; Base Fee = Elapsed Hours * hourly_rates[(veh_type - 1) * 2]
    mov bh, 0
    mov bl, temp_type
    dec bx                  ; 0=Moto, 1=Sedan, 2=SUV
    shl bx, 1               ; Word offset (0, 2, 4)
    mov bx, hourly_rates[bx]
    mov ax, temp_hours
    mul bx                  ; DX:AX = Elapsed Hours * Hourly Rate
    mov temp_base, ax

    ; Surcharge = 150 if overnight OR elapsed hours > 8
    mov temp_surcharge, 0
    cmp is_overnight, 1
    je apply_surcharge
    cmp temp_hours, 8
    jbe calc_total

apply_surcharge:
    mov temp_surcharge, surcharge_amt

calc_total:
    mov ax, temp_base
    add ax, temp_surcharge
    mov temp_total, ax

    ; Display Checkout Receipt 
    lea dx, rcpt_hdr
    mov ah, 09
    int 21h

    lea dx, rcpt_slot
    mov ah, 09
    int 21h
    mov ax, slot_idx
    inc ax                  ; Display 1..10
    call print_uint16

    lea dx, rcpt_tkt
    mov ah, 09
    int 21h
    mov ax, temp_ticket
    call print_uint16

    lea dx, rcpt_plate
    mov ah, 09
    int 21h
    mov ax, slot_idx
    mov bx, 12
    mul bx                  ; AX = slot_idx * 12
    lea dx, plate_strs
    add dx, ax
    mov ah, 09
    int 21h

    lea dx, rcpt_type
    mov ah, 09
    int 21h
    cmp temp_type, 1
    je prt_moto
    cmp temp_type, 2
    je prt_sedan
    lea dx, lbl_suv
    jmp prt_type_out
prt_moto:
    lea dx, lbl_moto
    jmp prt_type_out
prt_sedan:
    lea dx, lbl_sedan
prt_type_out:
    mov ah, 09
    int 21h

    lea dx, rcpt_hrs
    mov ah, 09
    int 21h
    mov ax, temp_hours
    call print_uint16
    lea dx, rcpt_hrs_unit
    mov ah, 09
    int 21h

    lea dx, rcpt_base
    mov ah, 09
    int 21h
    mov ax, temp_base
    call print_uint16

    lea dx, rcpt_sur
    mov ah, 09
    int 21h
    mov ax, temp_surcharge
    call print_uint16

    lea dx, rcpt_total
    mov ah, 09
    int 21h
    mov ax, temp_total
    call print_uint16

    ; Free Slot & Update Revenue 
    mov si, slot_idx
    mov veh_type[si], 0
    mov entry_hour[si], 0

    mov di, si
    shl di, 1               ; DI = slot_idx * 2
    mov ticket_ids[di], 0   ; Mark slot vacant

    ; Clear 12-byte plate slice with '$'
    mov ax, slot_idx
    mov bx, 12
    mul bx
    mov di, ax
    mov cx, 12
exit_clear_plate:
    mov plate_strs[di], '$'
    inc di
    loop exit_clear_plate

    dec occupied_slots
    mov ax, temp_total
    add total_revenue, ax

    lea dx, rcpt_done
    mov ah, 09
    int 21h

exit_proc_done:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
process_vehicle_exit endp

; Reads number into AX, sets CF=1 on error
read_uint16 proc
    push bx
    push cx
    push dx

    mov bx, 0
    mov cx, 0

ru_loop:
    mov ah, 01
    int 21h

    cmp al, 13
    je ru_enter

    cmp al, '0'
    jb ru_err
    cmp al, '9'
    ja ru_err

    sub al, 48
    mov ah, 0
    push ax

    mov ax, bx
    mov dx, 10
    mul dx
    mov bx, ax
    pop ax
    add bx, ax

    inc cx
    jmp ru_loop

ru_enter:
    cmp cx, 0
    je ru_err
    mov ax, bx
    clc
    jmp ru_done

ru_err:
    stc

ru_done:
    pop dx
    pop cx
    pop bx
    ret
read_uint16 endp

; Prints 16-bit number in AX
print_uint16 proc
    push ax
    push bx
    push cx
    push dx

    mov cx, 0
    mov bx, 10

pu_div:
    mov dx, 0
    div bx
    push dx
    inc cx
    cmp ax, 0
    jne pu_div

pu_print:
    pop dx
    add dl, 48
    mov ah, 02
    int 21h
    loop pu_print

    pop dx
    pop cx
    pop bx
    pop ax
    ret
print_uint16 endp

end
