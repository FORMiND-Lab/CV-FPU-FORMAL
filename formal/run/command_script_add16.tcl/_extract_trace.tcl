proc _extract_failed_traces {} {
    file mkdir traces
    set failed [getlemmas -status failed]
    if {[llength $failed] == 0} {
        puts "All lemmas proven, no traces to extract."
        return
    }
    foreach i $failed {
        set lemma [lindex $i 0]
        puts "========== FAILED LEMMA: $lemma =========="

        # 1) Structured counter-example dump (inputs to file)
        set txt_path "traces/trace_${lemma}.txt"
        catch { simcex $lemma -print -txt $txt_path } err1

        # 2) Waveform (FSDB) for Verdi debug
        set fsdb_path "traces/wave_${lemma}.fsdb"
        catch { simcex $lemma -fsdb $fsdb_path } err2

        # 3) Full all-signal dump via simcex -print to stdout
        puts "@@@SIMCEX_BEGIN $lemma@@@"
        catch { simcex $lemma -print } err3
        puts "@@@SIMCEX_END $lemma@@@"

        # 4) Lemma status and proof details
        puts "@@@PROOF_DETAILS $lemma@@@"
        catch { listproofs } err4

        # 5) Design signal mappings
        puts "@@@SIGNAL_MAPPINGS $lemma@@@"
        catch { report_dpv_mappings } err5

        puts "Traces for $lemma saved: $txt_path $fsdb_path"
    }
}
_extract_failed_traces
