// Behavioural 256 x 32 SRAM with fault injection (simulation only).
// Asynchronous read, synchronous write. One cell = one 32-bit word,
// solid 00000000 / FFFFFFFF data. fault_case selects a Table V fault set,
// injected at the paper's addresses. Mirrors model/golden.py exactly.
//
// fault_case: 0 none   1 SAF   2 TF   3 CFid   4 CFdrd   5 CFin
//             6 RDF&DRDF  7 IRF  8 CFtr  9 CFwd  10 WDF
`timescale 1ns/1ps
module fault_sram #(
    parameter AW = 8,
    parameter DW = 32,
    parameter NF = 8          // max faults per case
) (
    input  wire          clk,
    input  wire [3:0]    fault_case,
    input  wire [AW-1:0] addr,
    input  wire          wren,
    input  wire          rden,
    input  wire [DW-1:0] wdata,
    output reg  [DW-1:0] rdata
);
    localparam N = 1 << AW;
    localparam [DW-1:0] ONES = {DW{1'b1}};

    // fault types
    localparam T_NONE=0, T_SA=1, T_TF=2, T_CFID=3, T_CFIN=4, T_CFWD=5,
               T_WDF=6, T_RDF=7, T_DRDF=8, T_IRF=9, T_CFTR=10, T_CFDRD=11;

    reg [DW-1:0] mem [0:N-1];

    // fault table
    reg [3:0]    ft [0:NF-1];   // type
    reg [AW-1:0] fa [0:NF-1];   // aggressor / faulty cell
    reg [AW-1:0] fv [0:NF-1];   // victim
    reg [AW-1:0] fv2[0:NF-1];   // 2nd victim (WDF)
    reg          fx [0:NF-1];   // aggressor state / value
    reg          fy [0:NF-1];   // victim state (CFdrd)
    reg          fd [0:NF-1];   // 1 = up / rising, 0 = down / falling
    reg          fval[0:NF-1];  // stuck / forced value

    integer i, n;

    task add;
        input [3:0] t; input [AW-1:0] a, v, v2; input x, y, d, val;
        begin
            ft[n]=t; fa[n]=a; fv[n]=v; fv2[n]=v2; fx[n]=x; fy[n]=y;
            fd[n]=d; fval[n]=val; n=n+1;
        end
    endtask

    task load_case;
        input [3:0] c;
        begin
            n = 0;
            for (i = 0; i < NF; i = i + 1) ft[i] = T_NONE;
            case (c)
            1: begin // SAF: 0x10 stuck-at-0, 0x11 stuck-at-1
                add(T_SA, 8'h10, 0, 0, 0, 0, 0, 0);
                add(T_SA, 8'h11, 0, 0, 0, 0, 0, 1);
            end
            2: begin // TF: 0x08 can't store 1 (up), 0x07 can't store 0 (down)
                add(T_TF, 8'h08, 0, 0, 0, 0, 1, 0);
                add(T_TF, 8'h07, 0, 0, 0, 0, 0, 0);
            end
            3: begin // CFid: aggressor transition forces victim
                add(T_CFID, 8'h06, 8'h07, 0, 0, 0, 1, 0);
                add(T_CFID, 8'h09, 8'h08, 0, 0, 0, 1, 0);
                add(T_CFID, 8'h10, 8'h11, 0, 0, 0, 0, 1);
                add(T_CFID, 8'h13, 8'h12, 0, 0, 0, 0, 1);
            end
            4: begin // CFdrd: 8 primitives in 0x10..0x24
                add(T_CFDRD, 8'h10, 8'h11, 0, 0, 0, 0, 0);
                add(T_CFDRD, 8'h14, 8'h15, 0, 0, 1, 0, 0);
                add(T_CFDRD, 8'h18, 8'h19, 0, 1, 0, 0, 0);
                add(T_CFDRD, 8'h1C, 8'h1D, 0, 1, 1, 0, 0);
                add(T_CFDRD, 8'h13, 8'h12, 0, 0, 0, 0, 0);
                add(T_CFDRD, 8'h17, 8'h16, 0, 0, 1, 0, 0);
                add(T_CFDRD, 8'h1B, 8'h1A, 0, 1, 0, 0, 0);
                add(T_CFDRD, 8'h24, 8'h23, 0, 1, 1, 0, 0);
            end
            5: begin // CFin: aggressor transition inverts victim
                add(T_CFIN, 8'h05, 8'h08, 0, 0, 0, 1, 0);
                add(T_CFIN, 8'h12, 8'h09, 0, 0, 0, 0, 0);
            end
            6: begin // RDF at 0x08, DRDF at 0x09
                add(T_RDF,  8'h08, 0, 0, 0, 0, 0, 0);
                add(T_DRDF, 8'h09, 0, 0, 0, 0, 0, 0);
            end
            7: begin // IRF at 0x0A, 0x0B
                add(T_IRF, 8'h0A, 0, 0, 0, 0, 0, 0);
                add(T_IRF, 8'h0B, 0, 0, 0, 0, 0, 0);
            end
            8: begin // CFtr: <x; up> and <x; down> on 4 pairs (8 primitives)
                add(T_CFTR, 8'h05, 8'h08, 0, 0, 0, 1, 0);
                add(T_CFTR, 8'h05, 8'h08, 0, 0, 0, 0, 0);
                add(T_CFTR, 8'h1F, 8'h21, 0, 1, 0, 1, 0);
                add(T_CFTR, 8'h1F, 8'h21, 0, 1, 0, 0, 0);
                add(T_CFTR, 8'h12, 8'h09, 0, 0, 0, 1, 0);
                add(T_CFTR, 8'h12, 8'h09, 0, 0, 0, 0, 0);
                add(T_CFTR, 8'h26, 8'h23, 0, 1, 0, 1, 0);
                add(T_CFTR, 8'h26, 8'h23, 0, 1, 0, 0, 0);
            end
            9: begin // CFwd: write of x to aggressor also writes x to victim
                add(T_CFWD, 8'h05, 8'h08, 0, 0, 0, 0, 0);
                add(T_CFWD, 8'h1F, 8'h21, 0, 1, 0, 0, 0);
                add(T_CFWD, 8'h12, 8'h09, 0, 0, 0, 0, 0);
                add(T_CFWD, 8'h26, 8'h23, 0, 1, 0, 0, 0);
            end
            10: begin // WDF: transition write on word line 0x0B disturbs 0x0A, 0x0C
                add(T_WDF, 8'h0B, 8'h0A, 8'h0C, 0, 0, 0, 0);
            end
            default: ;
            endcase
        end
    endtask

    function bitof; input [DW-1:0] w; bitof = |w; endfunction

    initial begin
        for (i = 0; i < N; i = i + 1) mem[i] = {DW{1'b0}};
        load_case(fault_case);
    end
    always @(fault_case) load_case(fault_case);

    // ---------------- asynchronous read data (with read faults)
    integer k;
    always @(*) begin
        rdata = mem[addr];
        for (k = 0; k < NF; k = k + 1)
            if ((ft[k] == T_RDF || ft[k] == T_IRF) && fa[k] == addr)
                rdata = ~mem[addr];
    end

    // ---------------- synchronous write / read side effects
    // All memory updates are non-blocking, so the BIST core always samples
    // the pre-edge read data (no race, same result in every simulator).
    // Each op touches a given word at most once, except the SAF re-force,
    // which comes last and therefore wins.
    reg old_b, new_b, v_b;
    integer j;
    always @(posedge clk) begin
        if (wren) begin
            old_b = bitof(mem[addr]);
            v_b   = bitof(wdata);
            new_b = v_b;
            for (j = 0; j < NF; j = j + 1) begin
                if (ft[j] == T_SA && fa[j] == addr) new_b = fval[j];
                if (ft[j] == T_TF && fa[j] == addr) begin
                    if ( fd[j] && !old_b &&  v_b) new_b = 1'b0;
                    if (!fd[j] &&  old_b && !v_b) new_b = 1'b1;
                end
                if (ft[j] == T_CFTR && fv[j] == addr &&
                    bitof(mem[fa[j]]) == fx[j]) begin
                    if ( fd[j] && !old_b &&  v_b) new_b = 1'b0;
                    if (!fd[j] &&  old_b && !v_b) new_b = 1'b1;
                end
            end
            mem[addr] <= new_b ? ONES : {DW{1'b0}};
            for (j = 0; j < NF; j = j + 1) begin
                if ((ft[j] == T_CFID || ft[j] == T_CFIN) && fa[j] == addr &&
                    ((fd[j] && !old_b && new_b) || (!fd[j] && old_b && !new_b))) begin
                    if (ft[j] == T_CFID) mem[fv[j]] <= fval[j] ? ONES : {DW{1'b0}};
                    else                 mem[fv[j]] <= ~mem[fv[j]];
                end
                if (ft[j] == T_CFWD && fa[j] == addr && v_b == fx[j])
                    mem[fv[j]] <= fx[j] ? ONES : {DW{1'b0}};
                if (ft[j] == T_WDF && fa[j] == addr && old_b != new_b) begin
                    mem[fv[j]]  <= ~mem[fv[j]];
                    mem[fv2[j]] <= ~mem[fv2[j]];
                end
            end
            for (j = 0; j < NF; j = j + 1)
                if (ft[j] == T_SA) mem[fa[j]] <= fval[j] ? ONES : {DW{1'b0}};
        end else if (rden) begin
            old_b = bitof(mem[addr]);
            for (j = 0; j < NF; j = j + 1) begin
                if ((ft[j] == T_RDF || ft[j] == T_DRDF) && fa[j] == addr)
                    mem[addr] <= ~mem[addr];
                if (ft[j] == T_CFDRD && fa[j] == addr && old_b == fx[j] &&
                    bitof(mem[fv[j]]) == fy[j])
                    mem[fv[j]] <= ~mem[fv[j]];
            end
        end
    end
endmodule
