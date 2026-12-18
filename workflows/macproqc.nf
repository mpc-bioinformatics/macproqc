/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { paramsSummaryMap       } from 'plugin/nf-schema'
include { softwareVersionsToYAML } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { methodsDescriptionText } from '../subworkflows/local/utils_nfcore_macproqc_pipeline'
include { warnMissingRuns        } from '../subworkflows/local/utils_nfcore_macproqc_pipeline'

include { PREPARE_SPECTRA } from '../subworkflows/local/prepare_spectra'
include { IDENT_DDA } from '../subworkflows/local/ident_dda'
include { FEATUREDETECTION_DDA } from '../subworkflows/local/featuredetection_dda'
include { COLLECT_METRICS } from '../subworkflows/local/collect_metrics'
include { COLLECT_METRICS_DIA } from '../subworkflows/local/collect_metrics_dia'

include { HDF5TOMZQC } from '../modules/local/hdf5tomzqc'
include { QCVISUALIZATION } from '../modules/local/qcvisualization'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow MACPROQC {

    take:
    ch_samplesheet              // channel: samplesheet read in from --input (empty, if the metrics extraction is skipped)
    ch_input_hdf5               // channel: [ val(meta), path(hdf5) ] from --input_hdf5_dir (empty, if the metrics extraction is performed)
    skip_metrics_extraction     // boolean: skip the metrics extraction (spectra preparation, identification, metric collection) and use ch_input_hdf5
    skip_identification         // boolean: skip the identification (Comet + PIA) during the metrics extraction
    skip_feature_detection      // boolean: skip the feature detection (and its metrics) during the metrics extraction
    skip_mzqc_export            // boolean: skip the mzQC export
    skip_visualization          // boolean: skip the visualization
    is_dia                      // boolean: process the runs as DIA data (DIAuditor and mzML metrics, no identification)
    psi_ms_obo                  // val: path or URL of the PSI-MS controlled vocabulary (OBO), used for the metric names (currently only for DIA)
    ignore_failed_runs          // boolean: failed tasks reading the raw files (and of the DIA metrics and the mzQC export) are ignored, warn about the affected runs
    outdir
    spike_ins_table             // val: path to the spike-ins reference table (csv), or null to skip any spike in metric extraction
    fasta
    skip_decoy_generation
    decoy_string                // val: prefix of the decoy accessions (default 'DECOY_')
    comet_config_template       // val: path to comet config template, or null to use created default config
    label_modifications
    pia_fdr_threshold           // number: pia fdr threshold (default 0.01)
    pia_prefilter_threshold     // number: pia prefilter threshold (the FDR pre-filter or 0 / empty / null to skip prefiltering)
    output_table_type           // val: output table type for the QC visualization (default: csv)
    figure_format               // val: figure format for the QC visualization (default: plotly)

    main:

    def ch_versions = channel.empty()   // this channel needs to be filled, if the module/subworkflow return any versions NOT in the topic channel, but in the versions.yml file

    // the per-run metric HDF5 files: given via --input_hdf5_dir, or created by the metrics extraction
    def ch_hdf5 = ch_input_hdf5

    if (!skip_metrics_extraction) {
        // prepare the spectra files (strip the fasta_file before passing to PREPARE_SPECTRA)
        PREPARE_SPECTRA(
            ch_samplesheet.map { meta, spectrum_file -> [meta, spectrum_file] }
        )

        if (is_dia) {
            // DIA: the DIAuditor metrics and the ID-free mzML metrics (no identification, for now)
            COLLECT_METRICS_DIA(
                PREPARE_SPECTRA.out.mzmls,
                psi_ms_obo
            )

            ch_hdf5 = COLLECT_METRICS_DIA.out.hdf5

            if (ignore_failed_runs) {
                // warn about runs with failed (and ignored) DIAuditor, mzML metrics extraction or HDF5 files
                warnMissingRuns(
                    PREPARE_SPECTRA.out.mzmls,
                    COLLECT_METRICS_DIA.out.report,
                    { meta, file -> "Run '${meta.id}' (${file.name}): DIAuditor failed, the DIA metrics are missing." }
                )
                warnMissingRuns(
                    PREPARE_SPECTRA.out.mzmls,
                    COLLECT_METRICS_DIA.out.mzml_metrics,
                    { meta, file -> "Run '${meta.id}' (${file.name}): the mzML metrics extraction failed, the TIC, base peak and start time metrics are missing." }
                )
                warnMissingRuns(
                    COLLECT_METRICS_DIA.out.mzqc,
                    COLLECT_METRICS_DIA.out.hdf5,
                    { meta, file -> "Run '${meta.id}' (${file.name}): the HDF5 file of the metrics could not be created, all metrics are missing." }
                )
            }
        } else {
            // DDA: identification (unless skipped) and all metric extractions

            // without identification, no ID metrics are collected and the spike-in metrics use only the RT windows of the table
            def ch_pia_results = channel.empty()
            def ch_pia_psms = channel.empty()
            def ch_labelled_psm_mztab = channel.empty()

            if (!skip_identification) {
                // enable "label search" if the user has specified any label modifications (see also modules.config)
                def search_label_modifications = label_modifications?.trim() ? true : false

                // perform DDA identification and extract the respective metrics
                IDENT_DDA(
                    fasta,
                    skip_decoy_generation,
                    comet_config_template,
                    search_label_modifications,
                    PREPARE_SPECTRA.out.mzmls,
                    pia_fdr_threshold,
                    pia_prefilter_threshold,
                    decoy_string
                )

                ch_pia_psms = IDENT_DDA.out.pia_psms
                ch_pia_results = ch_pia_psms
                    .join(IDENT_DDA.out.pia_peptides)
                    .join(IDENT_DDA.out.pia_proteins)
                ch_labelled_psm_mztab = IDENT_DDA.out.pia_labelled_psms
            }

            // detect the features and map the (FDR-filtered) PSMs to them
            def ch_featurexml = channel.empty()
            if (!skip_feature_detection) {
                FEATUREDETECTION_DDA(
                    PREPARE_SPECTRA.out.mzmls,
                    ch_pia_psms
                )
                ch_featurexml = FEATUREDETECTION_DDA.out.featurexml
            }

            // collect all metrics (from mzML, raw, PIA results and features) and optionally also the spike-in XIC metrics
            COLLECT_METRICS(
                PREPARE_SPECTRA.out.mzmls,
                PREPARE_SPECTRA.out.uncompressed,
                ch_pia_results,
                ch_labelled_psm_mztab,
                ch_featurexml,
                spike_ins_table
            )

            ch_hdf5 = COLLECT_METRICS.out.hdf5

            if (!skip_feature_detection) {
                // always warn about runs without feature metrics: besides failed (and ignored) tasks, this also happens without
                // an error for mzML files with another extension than ".mzML" (e.g. ".mzml"), which OPENMS_FILEFILTER does not return
                warnMissingRuns(
                    PREPARE_SPECTRA.out.mzmls,
                    COLLECT_METRICS.out.feature_metrics,
                    { meta, file -> "Run '${meta.id}' (${file.name}): the feature metrics are missing, as the feature detection failed or the file extension is not '.mzML'." }
                )
            }

            if (ignore_failed_runs) {
                // warn about runs with failed (and ignored) vendor specific extractions, which only run on (uncompressed) Thermo/Bruker files
                def ch_vendor_raw = PREPARE_SPECTRA.out.uncompressed.filter { meta, _file -> meta.vendor in ['thermo', 'bruker'] }
                warnMissingRuns(
                    ch_vendor_raw,
                    COLLECT_METRICS.out.vendor_metrics,
                    { meta, file -> "Run '${meta.id}' (${file.name}): the instrument header metrics extraction failed, these metrics are missing." }
                )
                if (spike_ins_table) {
                    warnMissingRuns(
                        ch_vendor_raw,
                        COLLECT_METRICS.out.xic,
                        { meta, file -> "Run '${meta.id}' (${file.name}): the spike-in XIC extraction failed, spike-in metrics are missing." }
                    )
                }
            }
        }

        if (ignore_failed_runs) {
            // warn about runs with failed (and ignored) decompression / mzML conversion, or without any results
            def missing_metrics = is_dia ? 'the DIA metrics are missing' : 'mzML, identification and feature metrics are missing'
            warnMissingRuns(
                ch_samplesheet,
                PREPARE_SPECTRA.out.uncompressed,
                { meta, file -> "Run '${meta.id}' (${file}) could not be decompressed (or has an unsupported format or archive content)." }
            )
            warnMissingRuns(
                PREPARE_SPECTRA.out.uncompressed,
                PREPARE_SPECTRA.out.mzmls,
                { meta, file -> "Run '${meta.id}' (${file.name}) could not be converted to mzML: ${missing_metrics}." }
            )
            warnMissingRuns(
                ch_samplesheet,
                ch_hdf5,
                { meta, file -> "!!! Run '${meta.id}' (${file}) could not be processed and is MISSING IN ALL RESULTS !!!" }
            )
        }
    }

    if (!skip_mzqc_export) {
        // export the metrics to mzQC format (for DIA, with the metadata of the DIAuditor mzQC)
        HDF5TOMZQC(
            ch_hdf5
        )

        if (ignore_failed_runs) {
            // warn about runs with failed (and ignored) mzQC export
            warnMissingRuns(
                ch_hdf5,
                HDF5TOMZQC.out.mzqc,
                { meta, file -> "Run '${meta.id}' (${file.name}): the mzQC export failed, the mzQC file is missing." }
            )
        }
    }

    if (!skip_visualization) {
        // perform the visualization once over all runs (collect every per-run HDF5 into a single list, sorted by file name for a stable order)
        QCVISUALIZATION (
            ch_hdf5
                .map { _meta, hdf5 -> hdf5 }
                .collect(sort: { a, b -> a.name <=> b.name })
                .map { hdf5_files -> [ [ id: 'qc_visualization' ], hdf5_files ] },
            output_table_type,
            figure_format,
            (spike_ins_table && !is_dia) ? file(spike_ins_table, checkIfExists: true) : []   // [] = no spike-ins table (never for DIA)
        )
    }

    //
    // Collate and save software versions
    //
    def topic_versions = channel.topic("versions")
        .distinct()
        .branch { entry ->
            versions_file: entry instanceof Path
            versions_tuple: true
        }

    def topic_versions_string = topic_versions.versions_tuple
        .map { process, tool, version ->
            [ process[process.lastIndexOf(':')+1..-1], "  ${tool}: ${version}" ]
        }
        .groupTuple(by:0)
        .map { process, tool_versions ->
            tool_versions.unique().sort()
            "${process}:\n${tool_versions.join('\n')}"
        }

    def ch_collated_versions = softwareVersionsToYAML(ch_versions.mix(topic_versions.versions_file))
        .mix(topic_versions_string)
        .collectFile(
            storeDir: "${outdir}/pipeline_info",
            name: 'nf_core_'  +  'macproqc_software_'  + 'versions.yml',
            sort: true,
            newLine: true
        )
    emit:
    versions       = ch_versions                 // channel: [ path(versions.yml) ]
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
