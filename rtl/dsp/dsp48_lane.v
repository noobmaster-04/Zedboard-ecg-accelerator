`timescale 1ns / 1ps
`default_nettype none
// MAC=1: A2,D,B1 -> AD,B2 -> M -> P. MAC=0: combinational multiply.
module dsp48_lane #(
    parameter MAC = 1
) (
    input wire clk,
    input wire rst,
    input wire commit,
    input wire signed [17:0] x,
    input wire signed [17:0] y,
    input wire signed [17:0] b,
    output wire signed [47:0] p
);
    DSP48E1 #(
        .USE_DPORT(MAC ? "TRUE" : "FALSE"),
        .USE_MULT("MULTIPLY"),
        .USE_SIMD("ONE48"),
        .AREG(MAC),
        .ACASCREG(MAC),
        .DREG(MAC),
        .ADREG(MAC),
        .BREG(2 * MAC),
        .BCASCREG(2 * MAC),
        .MREG(MAC),
        .PREG(MAC),
        .CREG(0),
        .ALUMODEREG(0),
        .CARRYINREG(0),
        .CARRYINSELREG(0),
        .INMODEREG(0),
        .OPMODEREG(0)
    ) u_slice (
        .CLK(clk),
        .A({{12{x[17]}}, x}),
        .D({{7{y[17]}}, y}),
        .B(b),
        .C(48'b0),
        .P(p),
        .INMODE(MAC ? 5'b00100 : 5'b00000),
        .OPMODE(MAC ? 7'b0100101 : 7'b0000101),
        .ALUMODE(4'b0),
        .CARRYINSEL(3'b0),
        .CARRYIN(1'b0),
        .CARRYCASCIN(1'b0),
        .MULTSIGNIN(1'b0),
        .ACIN(30'b0),
        .BCIN(18'b0),
        .PCIN(48'b0),
        .CEA1(1'b1),
        .CEA2(1'b1),
        .CEB1(1'b1),
        .CEB2(1'b1),
        .CED(1'b1),
        .CEAD(1'b1),
        .CEM(1'b1),
        .CEP(commit),
        .CEC(1'b0),
        .CEALUMODE(1'b0),
        .CECTRL(1'b0),
        .CEINMODE(1'b0),
        .CECARRYIN(1'b0),
        .RSTA(rst),
        .RSTB(rst),
        .RSTD(rst),
        .RSTM(rst),
        .RSTP(rst),
        .RSTC(rst),
        .RSTCTRL(rst),
        .RSTINMODE(rst),
        .RSTALUMODE(rst),
        .RSTALLCARRYIN(rst)
    );
endmodule
`default_nettype wire
