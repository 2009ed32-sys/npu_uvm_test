set script_dir [file dirname [file normalize [info script]]]
set repo_root [file normalize [file join $script_dir ..]]
set project_file [file join $repo_root build uvm_trial uvm_trial.xpr]

set seed 20
if {$argc > 0} {
    set seed [lindex $argv 0]
}

if {![file exists $project_file]} {
    source [file join $script_dir create_project.tcl]
}

open_project $project_file
set_property xsim.simulate.runtime {all} [get_filesets sim_1]
set_property -dict [list \
    xsim.simulate.xsim.more_options "-sv_seed $seed" \
] [get_filesets sim_1]
puts "Running renewal UVM test with SystemVerilog seed $seed"
launch_simulation
close_sim
close_project
