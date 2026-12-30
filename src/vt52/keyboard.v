module keyboard(
   input clk,
   input reset,
   input [7:0] usb_kbd,
   input kbd_strobe,
   input keypad_application_mode,
   output reg scroll_request,
   output reg scroll_full,
   output reg [7:0] data,
   output reg valid,
   input ready
   );

   reg old_kbd_strobe;
   reg [7:0] usb_kbd_d, usb_kbd_d1;

   always @(posedge clk) begin
      old_kbd_strobe <= kbd_strobe;
      if (old_kbd_strobe != kbd_strobe) 
           usb_kbd_d <= usb_kbd;
   end

   // state: one hot encoding
   // idle is the normal state, reading USB keyboard events
   // key up/down are for key events
   // esc_char is for sending ESC- prefixed chars
   localparam state_idle         = 6'b000001;
   localparam state_key_down     = 6'b000100;
   localparam state_key_up       = 6'b001000;
   localparam state_esc_char     = 6'b010000;
   localparam state_keypad_char  = 6'b100000;

   localparam esc = 8'h1b;

   localparam keycode_regular = 2'b0x;
   localparam keycode_modifier = 2'b10;
   localparam keycode_escaped = 2'b11;

   reg [5:0] state;
   reg [6:0] usb_keycode;
   // shift, control & meta key status, bit order:
   // lshift, lcontrol, lmeta, rmeta, rcontrol, rshift
   // alt/meta key status, vt52 doesn't have meta, but I want to use
   // emacs & can't stand that Esc- business, so alt sends esc+keypress
   reg [5:0] modifier_pressed;
   wire shift_pressed = modifier_pressed[5] || modifier_pressed[0];
   wire control_pressed = modifier_pressed[4] || modifier_pressed[1];
   wire meta_pressed = modifier_pressed[3] || modifier_pressed[2];
   // caps lock
   reg caps_lock_active;
   // keymap
   wire [10:0] keymap_address;
   wire [7:0] keymap_data;
   // special char to send after ESC
   reg [7:0] special_data;
   reg [7:0] keypad_data;

   // The USB HID usage is zero-extended to the keymap's 8-bit key field.
   assign keymap_address = { 1'b0, caps_lock_active, shift_pressed, 1'b0, usb_keycode };

   // data is on of
   // 0xxxxxxx: regular ASCII key
   // 10xxxxxx: control/meta/shift or caps lock, each bit is a key, all 0 for caps lock
   // 11xxxxxx: special key, ESC + upper case ASCII (clear msb to get char)
   keymap_rom keymap_rom(.clk(clk),
                         .addr(keymap_address),
                         .dout(keymap_data)
                         );

reg old_kbd_strobe_d;
   // we don't need to do this on the pixel clock, we could use
   // something way slower, but it works
   always @(posedge clk) begin
      if (reset) begin
         state <= state_idle;

         data <= 0;
         valid <= 0;

         usb_keycode <= 0;

         modifier_pressed = 6'h00;
         caps_lock_active <= 0;
         special_data <= 0;
         keypad_data <= 0;
         scroll_request <= 0;
         scroll_full <= 0;
      end
      else if (valid) begin
         if (ready)
            valid <= 0;
      end
      else begin
        old_kbd_strobe_d <= old_kbd_strobe;
        usb_kbd_d1 <= usb_kbd_d;
        scroll_request <= 0;
        scroll_full <= 0;
        case (state)
          state_idle: begin
            if (old_kbd_strobe != old_kbd_strobe_d) begin
                  usb_keycode <= usb_kbd_d[6:0];
                  if ( usb_kbd_d1[7] ) begin
                     state <= state_key_up;
                  end
                  else begin
                     state <= state_key_down;
                  end
             end
          end
          state_key_up: begin
             // on key up we only care about released modifiers
             state <= state_idle;
             if (keymap_data[7:6] == keycode_modifier) begin
                // the released modifier is in keymap_data[5:0]
                // or 0 for caps lock
                modifier_pressed <= modifier_pressed & ~keymap_data[5:0];
             end
          end
          state_key_down: begin
          if (usb_keycode == 7'h4e) begin
             scroll_request <= 1;
             scroll_full <= shift_pressed;
             state <= state_idle;
          end
          else if (usb_keycode >= 7'h53 && usb_keycode <= 7'h63) begin
                casex (usb_keycode)
                     7'h53: state <= state_idle; // Num Lock
                     7'h54: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "o";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "/";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h55: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "j";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "*";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h56: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "m";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "-";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h57: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "k";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "+";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h58: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "M";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= 8'h0d;
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h59: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "q";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "1";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h5a: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "r";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "2";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h5b: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "s";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "3";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h5c: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "t";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "4";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h5d: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "u";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "5";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h5e: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "v";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "6";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h5f: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "w";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "7";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h60: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "x";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "8";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h61: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "y";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "9";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h62: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "p";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= "0";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     7'h63: begin
                        if (keypad_application_mode) begin
                           data <= esc;
                           valid <= 1;
                           keypad_data <= "?";
                           special_data <= "n";
                           state <= state_keypad_char;
                        end
                        else begin
                           data <= ".";
                           valid <= 1;
                           state <= state_idle;
                        end
                     end
                     default: state <= state_idle;
                endcase
             end
             else if (keymap_data == 0) begin
                // unrecognized key, just go back to idle
                state <= state_idle;
             end
             else begin
                casex (keymap_data[7:6])
                  keycode_regular: begin
                     // regular key, apply modifiers:
                     // control turns off 7th & 6th bits
                     // meta sends an ESC prefix
                     if (meta_pressed) begin
                        data <= esc;
                        valid <= 1;
                        state <= state_esc_char;
                        special_data <= {
                                         1'b0,
                                         control_pressed? 2'b00 : keymap_data[6:5],
                                         keymap_data[4:0]
                                         };
                     end
                     else begin
                        data <= {
                                 1'b0,
                                 control_pressed? 2'b00 : keymap_data[6:5],
                                 keymap_data[4:0]
                                 };
                        valid <= 1;
                        state <= state_idle;
                     end
                  end
                  keycode_escaped: begin
                     // escaped char, send Esc- and then the ascii value
                     // including the leading 1 (only uppercase and some symbols)
                     data <= esc;
                     valid <= 1;
                     state <= state_esc_char;
                     special_data <= {
                                      1'b0,
                                      control_pressed? 2'b00 : keymap_data[6:5],
                                      keymap_data[4:0]
                                      };
                  end
                  keycode_modifier: begin
                     // the pressed modifier is in keymap_data[5:0], or 0 for caps lock
                     state <= state_idle;
                     modifier_pressed <= modifier_pressed | keymap_data[5:0];
                     caps_lock_active <= caps_lock_active ^ ~|keymap_data[5:0];
                  end
                endcase
             end // else: !if(keymap_data == 0)
          end // case: state_key_down
          state_esc_char: begin
             // only send special char after ESC was successfully sent
             if (valid == 0) begin
                state <= state_idle;
                data <= {
                         1'b0,
                         control_pressed? 2'b00 : special_data[6:5],
                         special_data[4:0]
                         };
                valid <= 1;
             end
          end
          state_keypad_char: begin
             // Send ESC, ?, then the keypad-specific final byte.
             if (valid == 0) begin
                if (keypad_data != 0) begin
                   data <= keypad_data;
                   keypad_data <= 0;
                   valid <= 1;
                end
                else begin
                   data <= special_data;
                   valid <= 1;
                   state <= state_idle;
                end
             end
          end
            endcase // case (state)
      end // else: !if(valid)
   end // always @ (posedge clk)
endmodule
