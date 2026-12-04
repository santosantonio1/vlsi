`timescale 1ns/1ps

module tb_top_i2c_driver ();

    logic       clock  = 1'b0;
    logic       reset  = 1'b1;
    logic [7:0] data_p = 8'h00;
    logic       enable = 1'b0;
    logic       busy;
    logic       scl;
    wire        sda;

    // SCL de 100 kHz: 10 us por periodo, 5 us em 1 (Tabela 1, item 6)
    localparam realtime T_SCL    = 10us;
    localparam realtime T_ALTO   = 5us;
    localparam realtime T_BUF    = 5us;     // STOP ate a descida do busy
    localparam realtime TOL      = 1ns;     // folga para os atrasos da netlist (SDF)
    localparam logic [7:0] ADDR_W = 8'h70;  // 0111 000 + W (A2 = A1 = A0 = 0)

    i2c_driver i2c_driver1 (
        .clock(clock),
        .reset(reset),

        .data_p(data_p),
        .enable(enable),

        .busy(busy),
        .scl(scl),
        .sda(sda)
    );

    always begin //5 para ser 100MHz
        #(5ns) clock <= 1;
        #(5ns) clock <= 0;
    end

    pullup(sda);                            // resistor de pull-up do barramento

    typedef struct {
        logic [7:0] dado;
        bit         ack;                    // 1 = escravo responde ao endereco
    } pedido;

    typedef struct {
        string      teste;
        string      tipo;
        logic [7:0] esperado;
        logic [7:0] obtido;
    } divergencia;

    pedido      esperados    [$];           // transacoes que o DUT deve fazer, em ordem
    divergencia divergencias [$];

    int    total_testes       = 0;
    int    escritas_ok        = 0;
    int    nacks_ok           = 0;
    int    transacoes_abort   = 0;
    int    erros_scl          = 0;
    int    periodos_medidos   = 0;
    string teste_atual        = "reset";

    task automatic registrar(string tipo, logic [7:0] esperado = 8'h00, logic [7:0] obtido = 8'h00);
        divergencia d;
        d.teste    = teste_atual;
        d.tipo     = tipo;
        d.esperado = esperado;
        d.obtido   = obtido;
        divergencias.push_back(d);
        $display("[%0t] ERRO %s: %s (esperado 0x%02h, obtido 0x%02h)", $time, teste_atual, tipo, esperado, obtido);
    endtask

    // ------------------------------------------------------------------
    // Modelo do PCF8574A (escravo): so escrita
    // Le um bit a cada subida de SCL, da o ACK na descida depois do 8o
    // bit e solta o SDA na descida depois do 9o. Tambem e dreno aberto.
    // ------------------------------------------------------------------
    logic [6:0] end_escravo = 7'b0111_000;  // endereco do modelo (A2 A1 A0 = 000)
    logic       ack_drv     = 1'b0;
    bit         ativo       = 1'b0;
    int         nbit        = 0;
    int         nbyte       = 0;
    logic [7:0] sh;
    bit         endereco_ok = 1'b0;
    logic [7:0] porta       = 8'hFF;        // P7..P0 (quasi-bidirecional: sobe em 1)
    int         n_escritas  = 0;

    assign sda = ack_drv ? 1'b0 : 1'bz;

    // START e STOP: SDA muda com SCL em 1
    always @(negedge sda) if(reset === 1'b0 && scl === 1'b1) begin ativo = 1; nbit = 0; nbyte = 0; end
    always @(posedge sda) if(reset === 1'b0 && scl === 1'b1) begin ativo = 0; ack_drv = 0; end
    always @(posedge reset) begin ativo = 0; ack_drv = 0; end

    // le um bit a cada subida de SCL
    always @(posedge scl) if(reset === 1'b0 && ativo && nbit < 8) begin sh = {sh[6:0], sda}; nbit++; end

    // na descida depois do 8o bit: confere o endereco e da o ACK
    // na descida depois do 9o bit: solta o SDA
    always @(negedge scl) if(reset === 1'b0 && ativo) begin
        if(nbit == 8) begin
            if(nbyte == 0) endereco_ok = (sh == {end_escravo, 1'b0});
            if(endereco_ok) ack_drv = 1;
            if(nbyte > 0 && endereco_ok) begin  // "write to port"
                porta = sh;
                n_escritas++;
            end
            nbit = 9;
        end
        else if(nbit == 9) begin
            ack_drv = 0; nbit = 0; nbyte++;
        end
    end

    // ------------------------------------------------------------------
    // Monitor do barramento (independente do modelo)
    // Separa cada transacao entre START e STOP, guarda os bytes e os
    // bits de ACK e confere com a fila de esperados no STOP.
    // ------------------------------------------------------------------
    bit         mon_ativo  = 1'b0;
    int         mon_nbit   = 0;
    logic [7:0] mon_sh;
    logic [7:0] mon_bytes [$];
    logic       mon_acks  [$];
    int         esc_antes  = 0;             // n_escritas no START
    bit         stop_visto = 1'b0;
    realtime    t_stop     = 0;

    // medida do SCL (mesma ideia do testbench do divisor de clock):
    // instantes das bordas, periodo, tempo em 1, frequencia e duty cycle
    realtime    sub_t1      = 0;            // ultima subida do SCL
    bit         sub_valida  = 1'b0;
    realtime    per_calc    = 0;
    realtime    alto_calc   = 0;
    realtime    per_min     = 1s;
    realtime    per_max     = 0;
    realtime    alto_min    = 1s;
    realtime    alto_max    = 0;

    task automatic fim_transacao();
        pedido p;
        total_testes++;
        if(esperados.size() == 0) begin
            registrar("transacao inesperada", 8'h00, (mon_bytes.size() > 1) ? mon_bytes[1] : 8'h00);
            return;
        end
        p = esperados.pop_front();

        if(mon_bytes.size() == 0) begin
            registrar("STOP sem byte de endereco", ADDR_W, 8'h00);
        end
        else if(mon_bytes[0] !== ADDR_W) begin
            registrar("endereco errado", ADDR_W, mon_bytes[0]);
        end
        else if(p.ack) begin
            // START, 0x70, ACK, dado, ACK, STOP
            if(mon_bytes.size() != 2 || mon_acks.size() != 2)
                registrar($sformatf("formato errado (%0d bytes, %0d ACKs)", mon_bytes.size(), mon_acks.size()), p.dado, 8'h00);
            else if(mon_acks[0] !== 1'b0 || mon_acks[1] !== 1'b0)
                registrar("ACK nao visto no barramento", p.dado, mon_bytes[1]);
            else if(mon_bytes[1] !== p.dado)
                registrar("dado errado no barramento", p.dado, mon_bytes[1]);
            else if(n_escritas != esc_antes + 1 || porta !== p.dado)
                registrar("porta do PCF8574A nao recebeu o dado", p.dado, porta);
            else
                escritas_ok++;
        end
        else begin
            // NACK: START, 0x70, NACK, STOP (sem dado)
            if(mon_acks.size() != 1 || mon_acks[0] !== 1'b1)
                registrar($sformatf("NACK: %0d bits de ACK depois do endereco", mon_acks.size()), 8'h01, 8'h00);
            else if(mon_bytes.size() != 1)
                registrar("NACK: dado enviado depois do NACK", 8'h00, mon_bytes[1]);
            else if(n_escritas != esc_antes)
                registrar("NACK: porta escrita", 8'h00, porta);
            else
                nacks_ok++;
        end
    endtask

    // START: SDA cai com SCL em 1
    always @(negedge sda) if(reset === 1'b0 && scl === 1'b1) begin
        if(mon_ativo) registrar("START no meio da transacao");
        if(busy !== 1'b1) registrar("START com busy = 0", 8'h01, busy);
        mon_ativo  = 1'b1;
        mon_nbit   = 0;
        mon_bytes.delete();
        mon_acks.delete();
        esc_antes  = n_escritas;
        stop_visto = 1'b0;
        sub_valida = 1'b0;
    end

    // STOP: SDA sobe com SCL em 1
    always @(posedge sda) if(reset === 1'b0 && scl === 1'b1) begin
        if(!mon_ativo) begin
            registrar("STOP sem START");
        end
        else begin
            if(busy !== 1'b1) registrar("busy caiu antes do STOP", 8'h01, busy);
            // o STOP vem depois de um pulso proprio de SCL (SCL sobe e depois o SDA)
            if(mon_nbit != 1) registrar($sformatf("STOP fora do lugar (%0d subidas de SCL depois do ultimo byte)", mon_nbit));
            fim_transacao();
        end
        mon_ativo  = 1'b0;
        stop_visto = 1'b1;
        t_stop     = $realtime;
    end

    // subida do SCL: amostra o SDA e mede o periodo desde a subida anterior
    always @(posedge scl) if(reset === 1'b0 && mon_ativo) begin
        if(sda !== 1'b0 && sda !== 1'b1) registrar("SDA em X");

        if(sub_valida) begin
            per_calc = $realtime - sub_t1;
            periodos_medidos++;
            if(per_calc < per_min) per_min = per_calc;
            if(per_calc > per_max) per_max = per_calc;
            if(per_calc < T_SCL - TOL || per_calc > T_SCL + TOL) begin
                erros_scl++;
                registrar($sformatf("periodo do SCL = %0.3f us", per_calc / 1us));
            end
        end
        sub_t1     = $realtime;
        sub_valida = 1'b1;

        if(mon_nbit < 8) begin
            mon_sh = {mon_sh[6:0], sda};
            mon_nbit++;
            if(mon_nbit == 8) mon_bytes.push_back(mon_sh);
        end
        else begin
            mon_acks.push_back(sda);    // 9o pulso: 0 = ACK, 1 = NACK
            mon_nbit = 0;
        end
    end

    // descida do SCL: tempo em 1 (metade do periodo)
    always @(negedge scl) if(reset === 1'b0 && mon_ativo && sub_valida) begin
        alto_calc = $realtime - sub_t1;
        if(alto_calc < alto_min) alto_min = alto_calc;
        if(alto_calc > alto_max) alto_max = alto_calc;
        if(alto_calc < T_ALTO - TOL || alto_calc > T_ALTO + TOL) begin
            erros_scl++;
            registrar($sformatf("SCL em 1 por %0.3f us", alto_calc / 1us));
        end
    end

    // busy so desce depois do STOP, com o barramento livre por 5 us
    always @(negedge busy) if(reset === 1'b0) begin
        if(mon_ativo || !stop_visto) begin
            registrar("busy caiu sem STOP", 8'h01, 8'h00);
        end
        else if($realtime - t_stop < T_BUF - TOL || $realtime - t_stop > T_BUF + TOL) begin
            registrar($sformatf("busy caiu %0.3f us depois do STOP", ($realtime - t_stop) / 1us));
        end
    end

    // ------------------------------------------------------------------
    // Estimulos: mudam na borda de descida de clock
    // ------------------------------------------------------------------

    // pede uma escrita e registra a transacao esperada;
    // busy tem que subir no ciclo seguinte ao enable
    task automatic send_byte(logic [7:0] dado, bit ack = 1'b1);
        pedido p;
        @(negedge clock);
        if(busy !== 1'b0) registrar("enable com busy = 1 no send_byte", 8'h00, busy);
        data_p = dado;
        enable = 1'b1;
        p.dado = dado;
        p.ack  = ack;
        esperados.push_back(p);
        stop_visto = 1'b0;                      // a nova transacao ainda nao terminou
        @(negedge clock);
        enable = 1'b0;
        if(busy !== 1'b1) registrar("busy nao subiu no ciclo seguinte ao enable", 8'h01, busy);
    endtask

    // pulso em enable que o DUT deve ignorar (busy = 1)
    task automatic pulso_ignorado(logic [7:0] dado);
        @(negedge clock);
        if(busy !== 1'b1) registrar("pulso_ignorado com busy = 0", 8'h01, busy);
        data_p = dado;
        enable = 1'b1;
        @(negedge clock);
        enable = 1'b0;
    endtask

    task automatic esperar_us(real n);
        repeat(int'(n * 100)) @(negedge clock);
    endtask

    // espera todas as transacoes esperadas sairem e o busy cair
    task automatic esperar_fim();
        longint limite;
        limite = (esperados.size() + 1) * 30000;    // ~300 us por transacao
        while((esperados.size() != 0 || busy !== 1'b0) && limite > 0) begin
            @(negedge clock);
            limite--;
        end
        while(esperados.size() != 0) begin
            pedido p;
            p = esperados.pop_front();
            total_testes++;
            registrar("transacao nao vista", p.dado, 8'h00);
        end
        if(busy !== 1'b0) registrar("busy preso em 1", 8'h00, busy);
        repeat(3) @(negedge clock);
    endtask

    // repouso: SCL = 1, SDA solto (1 pelo pull-up) e busy = 0 por n ciclos
    task automatic checar_repouso(int n);
        int falhas = 0;
        total_testes++;
        repeat(n) begin
            @(negedge clock);
            if(scl !== 1'b1 || sda !== 1'b1 || busy !== 1'b0) falhas++;
        end
        if(falhas != 0) registrar($sformatf("fora do repouso em %0d ciclos", falhas), 8'h01, 8'h00);
    endtask

    // reset assincrono fora da borda do clock: SCL, SDA e busy
    // precisam ir para o repouso antes da proxima subida do clock
    task automatic reset_assincrono();
        @(negedge clock);
        #(1ns);
        if(busy !== 1'b1) registrar("reset_assincrono fora da transacao", 8'h01, busy);
        reset = 1'b1;
        #(2ns);                                 // ainda faltam 2 ns para a subida do clock
        total_testes++;
        if(scl !== 1'b1)  registrar("reset: SCL nao foi para 1 na hora", 8'h01, scl);
        if(sda !== 1'b1)  registrar("reset: SDA nao foi solto na hora", 8'h01, sda);
        if(busy !== 1'b0) registrar("reset: busy nao caiu na hora", 8'h00, busy);
        if(mon_ativo) transacoes_abort++;
        mon_ativo  = 1'b0;
        stop_visto = 1'b0;
        sub_valida = 1'b0;
        esperados.delete();
        repeat(3) @(negedge clock);
        reset = 1'b0;
    endtask

    // espera o modelo chegar ao bit n do byte b com SCL em 0 e o SDA
    // ja com o bit do mestre (meio do SCL em 0)
    task automatic esperar_bit(int b, int n);
        wait(ativo && nbyte == b && nbit == n);
        @(negedge scl);
        esperar_us(3.0);
    endtask

    task automatic imprimir_relatorio_verificacao();
        int fd;

        fd = $fopen("relatorio_verificacao.txt", "w");

        $fdisplay(fd, "================ RELATORIO DE VERIFICACAO ================");
        $fdisplay(fd, "Testes aplicados            : %0d", total_testes);
        $fdisplay(fd, "Escritas corretas na porta  : %0d", escritas_ok);
        $fdisplay(fd, "NACKs tratados corretamente : %0d", nacks_ok);
        $fdisplay(fd, "Transacoes abortadas (reset): %0d", transacoes_abort);
        $fdisplay(fd, "Divergencias encontradas    : %0d", divergencias.size());
        $fdisplay(fd, "---------------------- SCL ----------------------");
        $fdisplay(fd, "Periodos medidos            : %0d", periodos_medidos);
        $fdisplay(fd, "Periodo minimo / maximo     : %0.4f us / %0.4f us", per_min / 1us, per_max / 1us);
        $fdisplay(fd, "Frequencia (pior caso)      : %0.3f kHz", 1.0e6 / (per_min / 1ns));
        $fdisplay(fd, "Tempo em 1 minimo / maximo  : %0.4f us / %0.4f us", alto_min / 1us, alto_max / 1us);
        $fdisplay(fd, "Duty cycle                  : %0.2f %%", 100.0 * alto_max / per_max);
        $fdisplay(fd, "Erros de tempo do SCL       : %0d", erros_scl);

        if(divergencias.size() == 0) begin
            $fdisplay(fd, "Resultado: i2c_driver conforme o esperado em todos os testes.");
        end else begin
            $fdisplay(fd, "Resultado: divergencias encontradas nos seguintes casos:");
            $fdisplay(fd, "----------------------------------------------------------------------------------------");
            $fdisplay(fd, " Teste                        | Esperado | Obtido | Tipo");
            $fdisplay(fd, "----------------------------------------------------------------------------------------");

            foreach(divergencias[i]) begin
                $fdisplay(fd, " %-28s |   0x%02h   |  0x%02h  | %s",
                divergencias[i].teste, divergencias[i].esperado, divergencias[i].obtido, divergencias[i].tipo);
            end

            $fdisplay(fd, "----------------------------------------------------------------------------------------");
        end

        $fdisplay(fd, "============================================================");
        $fclose(fd);
    endtask

    localparam logic [7:0] PADROES [4] = '{8'hA5, 8'h00, 8'hFF, 8'h3C};

    // watchdog global: um DUT travado nao deixa a simulacao presa
    // (a simulacao completa leva cerca de 11 ms)
    initial begin
        #(40ms);
        registrar("timeout global da simulacao");
        imprimir_relatorio_verificacao();
        $display("Testes: %0d, escritas ok: %0d, NACKs ok: %0d, divergencias: %0d, erros de SCL: %0d (TIMEOUT)",
                 total_testes, escritas_ok, nacks_ok, divergencias.size(), erros_scl);
        $finish;
    end

    initial begin
        // reset assincrono: ativo desde o instante 0
        reset = 1'b1;
        repeat(5) @(negedge clock);
        reset = 1'b0;

        teste_atual = "T1 repouso";
        checar_repouso(1000);

        // T2: escritas com os padroes; o monitor confere 0x70 (T6) e o periodo (T11)
        foreach(PADROES[i]) begin
            teste_atual = $sformatf("T2 escrita %02h", PADROES[i]);
            send_byte(PADROES[i]);
            esperar_fim();
        end

        // T3: busy fica em 1 durante toda a transacao (o monitor confere
        // a subida no send_byte e a descida 5 us depois do STOP)
        teste_atual = "T3 busy";
        send_byte(8'h81);
        begin
            automatic int falhas = 0;
            total_testes++;
            while(mon_ativo || !stop_visto) begin
                @(negedge clock);
                if(busy !== 1'b1) falhas++;
            end
            if(falhas != 0) registrar($sformatf("busy em 0 por %0d ciclos na transacao", falhas), 8'h01, 8'h00);
        end
        esperar_fim();

        // T4: enable com busy = 1 em cada fase da transacao
        teste_atual = "T4 pedido durante o envio";
        send_byte(8'h5A);
        pulso_ignorado(8'h11);                              // logo depois do enable
        esperar_us(5.0);   pulso_ignorado(8'h22);           // no START
        esperar_bit(0, 4); pulso_ignorado(8'h33);           // no endereco
        wait(ativo && nbyte == 0 && nbit == 9);
        esperar_us(6.0);   pulso_ignorado(8'h44);           // no ACK do endereco (SCL em 1)
        esperar_bit(1, 2); pulso_ignorado(8'h55);           // no dado
        wait(!mon_ativo);  pulso_ignorado(8'h66);           // no barramento livre depois do STOP
        esperar_fim();
        checar_repouso(5000);

        // T5: data_p muda a cada 1 us durante a transacao
        teste_atual = "T5 dado muda no envio";
        send_byte(8'hC3);
        while(busy === 1'b1) begin
            esperar_us(1.0);
            data_p = $urandom;
        end
        esperar_fim();

        // T6: endereco 0x70 e conferido pelo monitor em todas as transacoes
        teste_atual = "T6 endereco";
        send_byte(8'h70);
        esperar_fim();

        // T7: modelo em outro endereco: NACK, STOP sem dado e busy volta a 0
        teste_atual = "T7 NACK";
        end_escravo = 7'b0111_001;
        send_byte(8'h99, 1'b0);
        esperar_fim();
        end_escravo = 7'b0100_000;                          // endereco do PCF8574 (sem A)
        send_byte(8'h66, 1'b0);
        esperar_fim();
        end_escravo = 7'b0111_000;
        teste_atual = "T7 escrita depois do NACK";
        send_byte(8'h99);
        esperar_fim();

        // T8: reset no meio do dado (SCL em 0, SDA puxado pelo mestre)
        teste_atual = "T8 reset no dado";
        send_byte(8'h00);
        esperar_bit(1, 3);
        reset_assincrono();
        checar_repouso(2000);
        send_byte(8'h24);
        esperar_fim();

        // T8: reset no START (SCL em 1 e SDA em 0)
        teste_atual = "T8 reset no START";
        send_byte(8'hE7);
        esperar_us(4.0);
        reset_assincrono();
        checar_repouso(2000);
        send_byte(8'h7E);
        esperar_fim();

        // T9: enable no ciclo seguinte a descida do busy
        teste_atual = "T9 escritas seguidas";
        begin
            automatic logic [7:0] seq [4] = '{8'h11, 8'h22, 8'h33, 8'h44};
            send_byte(seq[0]);
            for(int k = 1; k < 4; k++) begin
                @(negedge busy);
                send_byte(seq[k]);
            end
            esperar_fim();
        end

        // T10: bytes aleatorios, com intervalo aleatorio entre transacoes
        for(int i = 0; i < 20; i++) begin
            logic [7:0] b;
            b = $urandom;
            teste_atual = $sformatf("T10 aleatorio %0d", i);
            send_byte(b);
            esperar_fim();
            repeat($urandom_range(0, 50)) @(negedge clock);
        end

        repeat(10) @(negedge clock);
        imprimir_relatorio_verificacao();
        $display("Testes: %0d, escritas ok: %0d, NACKs ok: %0d, divergencias: %0d, erros de SCL: %0d",
                 total_testes, escritas_ok, nacks_ok, divergencias.size(), erros_scl);
        $display("SCL: periodo %0.4f a %0.4f us, em 1 %0.4f a %0.4f us",
                 per_min / 1us, per_max / 1us, alto_min / 1us, alto_max / 1us);
        $finish;
    end

endmodule
