`timescale 1ns/1ps
 

 module tb_hello ();
    
    initial begin
        $display("Hello, World!");
        #10;
        $display("time = %0t", $time);
        $finish;
    end

 endmodule