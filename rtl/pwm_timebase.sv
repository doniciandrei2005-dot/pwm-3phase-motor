`timescale 1ns/1ps

module pwm_timebase (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        en_i,
    input  logic [15:0] period_i,
    input  logic [7:0]  prescaler_i,
    input  logic        mode_i,       

    output logic        upd_event_o,  
    output logic [15:0] counter_o
);

logic [15:0] cnt;
logic [7:0]  presc_cnt;
logic dir;

always_ff @(posedge clk) begin
    upd_event_o <= 0;                  

    if (!rst_n) begin
        cnt       <= 0;
        presc_cnt <= 0;
        dir <= 0;
    end else if (en_i) begin
        if (presc_cnt < prescaler_i) begin
            presc_cnt <= presc_cnt + 1;
        end else begin
            presc_cnt <= 0;
            // main counter: moves once per prescaler round
            if (mode_i == 0) begin
                // edge mode: 0 
                if (cnt >= period_i) begin
                    cnt         <= 0;
                    upd_event_o <= 1;
                end else begin
                    cnt <= cnt + 1;
                end
            end else begin
                // center mode: 1
                if (cnt == 1 && dir == 1) upd_event_o <= 1;
                if (cnt >= period_i) begin 
                    dir <= 1;
                    cnt <= cnt - 1;
                end else if (cnt == 0) begin
                    dir <= 0;
                    cnt <= cnt + 1;
                end else if (dir == 0) cnt <= cnt + 1;
                else cnt <= cnt - 1;
            end
        end
    end else begin
        cnt       <= 0;
        presc_cnt <= 0;
        dir <= 0;
    end
end

assign counter_o = cnt;

endmodule