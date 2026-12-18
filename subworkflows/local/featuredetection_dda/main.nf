include { OPENMS_FILEFILTER } from '../../../modules/nf-core/openms/filefilter/main'
include { OPENMS_FEATUREFINDERMULTIPLEX } from '../../../modules/local/openms/featurefindermultiplex/main'
include { OPENMS_IDMAPPER } from '../../../modules/local/openms/idmapper/main'

workflow FEATUREDETECTION_DDA {
    take:
    ch_mzml     // channel: [ val(meta), path(mzml) ]
    ch_psms     // channel: [ val(meta), path(psms) ] - the filtered PSMs (no decoys, all are mapped) as mzid, or [] for runs without results. May be empty (no identification)

    main:

    // remove everything not needed for the feature detection (e.g. chromatograms and empty spectra)
    OPENMS_FILEFILTER(ch_mzml)

    OPENMS_FEATUREFINDERMULTIPLEX(OPENMS_FILEFILTER.out.mzml)

    // pair the features with the PSMs of the run: features without PSMs (no results or no identification) are kept as they are
    ch_features = OPENMS_FEATUREFINDERMULTIPLEX.out.featureXML
        .map { meta, featurexml -> [ meta.id, [ meta, featurexml ] ] }
        .join(ch_psms.map { meta, psms -> [ meta.id, psms ] }, by: 0, remainder: true)
        .filter { _id, features, _psms -> features != null }    // drops the PSMs of runs without features (failed and ignored)
        .map { _id, features, psms -> [ features[0], features[1], psms ?: [] ] }
        .branch { meta, featurexml, psms ->
            identified: psms
            unidentified: true
                return [ meta, featurexml ]
        }

    OPENMS_IDMAPPER(ch_features.identified)

    emit:
    featurexml = OPENMS_IDMAPPER.out.featureXML.mix(ch_features.unidentified)   // channel: [ val(meta), path(featurexml) ]
}
