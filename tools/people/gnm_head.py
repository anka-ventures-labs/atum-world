"""The shape of a face as Google's GNM head finds it in the three pictures: one identity for all of them, each with its own pose and look.

    python picture.py NAME views        (this environment) writes NAME/gnm_views.npz: the pictures, where each begins, the lens
    $GNM gnm_head.py NAME               (GNM's own environment) writes NAME/gnm.npz

GNM (https://github.com/google/GNM, Apache 2.0, the weights too) needs Python 3.12 and an environment of its own: a clone of it and `pip install -e ".[predict]"`.
$GNM is the python of that environment; make.py runs both lines before the fit if it is set, and goes on without if it is not. Four minutes on four cores without
a graphics card, 7 GB of memory, 3.4 GB of weights fetched once into ~/.cache/gnm. The pictures stay on this machine.

Only the shape is taken, as a guide for our own mesh: picture.head() draws the head towards it. **The lens is given and not guessed**: GNM takes the longer side of a picture for
its focal length, a wide angle at arm's length, and made Lead's cheek 5 mm too broad with it.

gnm.npz: px, the points of its skin in the front picture (pixels of the file), depth, metres before that camera (known up to one factor), F its faces, ears which are ears.
"""
import os, sys, time
import numpy as np


def stacked(views):
    """Pictures of one size, the narrower ones made broader with their last column: GNM's fitter takes a stack."""
    w = max(v.shape[1] for v in views); return [np.pad(v, ((0, 0), (0, w-v.shape[1]), (0, 0)), mode='edge') for v in views]


def through(X, w2c, focal, middle, x0=0):
    """Points before a camera: pixels of the file, and depth."""
    q = X@w2c[:3, :3].T+w2c[:3, 3]; return q[:, :2]/q[:, 2:]*focal+middle+[x0, 0], q[:, 2]


def fitted(views, lens):
    """GNM's own fitter for several pictures of one person. `lens`: focal length in pixels. Gives the model and what was found."""
    from gnm.prediction import gnm_loader
    from gnm.prediction.fitter import collection, first_order_fitter, forward, parameters
    from gnm.prediction.fitter.losses import face_losses
    from gnm.prediction.fitter.processors import box, gmr as regressor, image_io, intrinsics, landmark_weights, landmarks as marks, pipeline, pnp_initializer
    from gnm.prediction.fitter.scenarios import collection_builder, presets, scenario
    from gnm.prediction.models import catalog
    from gnm.prediction.predictors import gmr, landmarks
    from gnm.prediction.predictors.detectors import iterative_detector
    from gnm.shape import gnm_jax, gnm_numpy
    kind = dict(version=gnm_numpy.GNMMajorVersion.V4, variant=gnm_numpy.GNMVariant.HEAD); began = time.time(); run = lambda *p: pipeline.ProcessorPipeline(processors=p)
    finder = landmarks.LandmarkModel.from_remote(preset=catalog.LandmarkModelPreset.VIT_LARGE, **kind); g = gnm_loader.load_gnm_from_remote(gnm_numpy.GNM, **kind); gj = gnm_jax.GNM.from_gnm(g)
    b = collection_builder.CollectionBuilder.from_scenario(scenario.Scenario.SINGLE_PERSON_IMAGES, gnm_np=g, image_processor=image_io.ImageProcessor.from_images(views))
    seen, now = run(b.processors[0], box.IndependentImageBoxProcessor(detector=iterative_detector.IterativeDetector(model=finder)), marks.DenseLandmarksProcessor(model=finder, refinement_steps=0), *b.processors[1:], landmark_weights.OutOfFrameWeightsProcessor()).process(collection.Collection(), parameters.FittingParameters())
    print('marks found, %.0f s' % (time.time()-began), flush=True); del finder
    model = gmr.GMRModel.from_remote(preset=catalog.GMRModelPreset.VIT_LARGE, signature='inference_with_camera_to_image', **kind)
    fitter = first_order_fitter.FirstOrderFitter(stages=presets.same_person_preset(), forward_fn=lambda parameters, collection: forward.landmark_fitting_forward(gnm_jnp=gj, parameters=parameters, collection=collection), losses=face_losses.build_face_loss(gnm_np=g), verbose=False)
    _, now = run(intrinsics.IntrinsicsFromImageSizeProcessor(focal_scale=lens/max(views[0].shape[:2])), regressor.GMRProcessor(model=model, gnm_np=g), pnp_initializer.GNMPnPInitializer(gnm_np=g), fitter).process(seen, now)
    print('fitted, %.0f s' % (time.time()-began), flush=True); return g, now


if __name__ == '__main__':
    NAME = sys.argv[1]; at = os.path.join(os.environ.get('ATUM_HUMANS') or os.path.expanduser('~/.local/share/atum-world/humans'), NAME)+'/'; Z = np.load(at+'gnm_views.npz'); a, cut = Z['a'], Z['cut']
    g, found = fitted(stacked([a[:, cut[i]:cut[i+1], ::-1].copy() for i in range(3)]), float(Z['lens'])); p, c = found.gnm, found.camera
    of = lambda v, d: (lambda v: v.reshape(-1, *v.shape[v.ndim-d:]))(np.asarray(v)); names = list(g.vertex_group_names); skin = g.vertex_groups[names.index('skin_exterior')] > .5; who = of(p.identity.value, 1)[0]
    X = g(identity=who, expression=of(p.expression.value, 1)[0], rotations=of(p.rotations.value, 2)[0], translation=of(p.translation.value, 1)[0]); px, deep = through(X, of(c.world_to_camera_matrix, 2)[0], of(c.focal_length.value, 1)[0], of(c.principal_point.value, 1)[0], cut[0])
    np.savez(at+'gnm.npz', px=px, depth=deep, F=g.triangles[skin[g.triangles].all(1)], ears=g.vertex_groups[names.index('ears')] > .5, identity=who)
    print('shape found: numbers of %.1f on the whole, %.1f at most (3 is much)' % (np.sqrt((who[:170]**2).mean()), np.abs(who[:170]).max()))
