`timescale 1ns/1ps

module i2c_driver
#(
    parameter logic [2:0] A_PINS = 3'b000  // A2 A1 A0 do PCF8574A (Tabela 1)
)
(
    input  logic       clock,
    input  logic       reset,

    input  logic [7:0] data_p,
    input  logic       enable,

    output logic       busy,
    output logic       scl,
    inout  wire        sda
);

// endereco de escrita: 0111 A2 A1 A0 + R/W = 0 (0x70 com A = 000)
localparam logic [7:0] ADDR_W  = {4'b0111, A_PINS, 1'b0};
// cada bit tem 4 quartos; 100 MHz / (4 x 100 kHz) = 250 ciclos por quarto
localparam int         QUARTER = 250;

typedef enum logic [2:0] {S_IDLE, S_START, S_ADDR, S_ACK_ADDR, S_DATA, S_ACK_DATA, S_STOP, S_BUF} i2c_state_e;

i2c_state_e state;

logic [7:0] q_cnt;      // 0 a 249 ciclos dentro do quarto
logic       q_tick;     // ultimo ciclo do quarto
logic [1:0] phase;      // quarto atual do bit
logic [2:0] bit_cnt;    // 0 a 7 bits do byte
logic [7:0] shreg;      // byte sendo enviado, MSB primeiro
logic [7:0] data_reg;   // data_p travado no enable
logic       sda_low;    // 1 = puxa SDA para 0, 0 = solta (pull-up externo)
logic [1:0] sda_sync;   // sincroniza a leitura do ACK
logic       nack;

// SDA e dreno aberto: so puxa para 0 ou solta
assign sda    = sda_low ? 1'b0 : 1'bz;
assign q_tick = (q_cnt == 8'(QUARTER - 1));

// SDA vem do escravo (assincrono ao clock): 2 flip-flops
always_ff @(posedge clock or posedge reset) begin
    if(reset) begin
        sda_sync <= 2'b11;
    end
    else begin
        sda_sync <= {sda_sync[0], sda};
    end
end

// START, endereco, ACK, dado, ACK e STOP
always_ff @(posedge clock or posedge reset) begin
    if(reset) begin
        state    <= S_IDLE;
        q_cnt    <= 0;
        phase    <= 0;
        bit_cnt  <= 0;
        shreg    <= 8'h00;
        data_reg <= 8'h00;
        nack     <= 1'b0;
        busy     <= 1'b0;
        scl      <= 1'b1;   // barramento livre: SCL = 1 e SDA solto
        sda_low  <= 1'b0;
    end
    else begin
        // gerador de tempo: 4 quartos de 250 ciclos por bit
        if(state != S_IDLE) begin
            if(q_tick) begin
                q_cnt <= 0;
                phase <= phase + 1;
            end
            else begin
                q_cnt <= q_cnt + 1;
            end
        end

        case(state)
            S_IDLE: begin
                scl     <= 1'b1;
                sda_low <= 1'b0;
                busy    <= 1'b0;
                // enable com o bloco livre: trava o dado e comeca
                if(enable) begin
                    data_reg <= data_p;
                    shreg    <= ADDR_W;
                    busy     <= 1'b1;
                    q_cnt    <= 0;
                    phase    <= 0;
                    state    <= S_START;
                end
            end

            // START: SDA cai com SCL em 1
            S_START: begin
                if(q_tick) begin
                    case(phase)
                        2'd0: sda_low <= 1'b1;
                        2'd3: begin
                            scl     <= 1'b0;
                            bit_cnt <= 0;
                            state   <= S_ADDR;
                        end
                        default: ;
                    endcase
                end
            end

            // um bit por periodo de SCL: muda SDA com SCL em 0, SCL sobe na metade
            S_ADDR, S_DATA: begin
                if(q_tick) begin
                    case(phase)
                        2'd0: sda_low <= ~shreg[7];
                        2'd1: scl     <= 1'b1;
                        2'd3: begin
                            scl   <= 1'b0;
                            shreg <= {shreg[6:0], 1'b0};
                            if(bit_cnt == 7) begin
                                state <= (state == S_ADDR) ? S_ACK_ADDR : S_ACK_DATA;
                            end
                            else begin
                                bit_cnt <= bit_cnt + 1;
                            end
                        end
                        default: ;
                    endcase
                end
            end

            // 9o bit: solta SDA e le o ACK no meio do SCL em 1
            S_ACK_ADDR, S_ACK_DATA: begin
                if(q_tick) begin
                    case(phase)
                        2'd0: sda_low <= 1'b0;
                        2'd1: scl     <= 1'b1;
                        2'd2: nack    <= sda_sync[1];
                        2'd3: begin
                            scl <= 1'b0;
                            // sem ACK no endereco: nao manda o dado
                            if(state == S_ACK_ADDR && !nack) begin
                                shreg   <= data_reg;
                                bit_cnt <= 0;
                                state   <= S_DATA;
                            end
                            else begin
                                state <= S_STOP;
                            end
                        end
                    endcase
                end
            end

            // STOP: SDA sobe com SCL em 1
            S_STOP: begin
                if(q_tick) begin
                    case(phase)
                        2'd0: sda_low <= 1'b1;
                        2'd1: scl     <= 1'b1;
                        2'd3: begin
                            sda_low <= 1'b0;
                            state   <= S_BUF;
                        end
                        default: ;
                    endcase
                end
            end

            // barramento livre por 2 quartos (5 us) antes do proximo START
            S_BUF: begin
                if(q_tick && phase == 2'd1) begin
                    busy  <= 1'b0;
                    state <= S_IDLE;
                end
            end

            default: state <= S_IDLE;
        endcase
    end
end

endmodule
