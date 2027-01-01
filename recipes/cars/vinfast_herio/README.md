# A VinFast Herio Green, as a Green SM taxi

The fleet version of the VF 5. Everything but its numbers is in [recipes/cars/vinfast_vf5](../vinfast_vf5). Its folder in `assets/cars` builds on the VF 5's
and holds only the parts that differ, with their traced shade. Make it again after every new build of the VF 5:

```sh
PYTHON=~/car-env/bin/python BLENDER=/path/to/Blender sh recipes/cars/vinfast_herio/build.sh ~/herio-build
```

Set `BASE` and `ASSET` to absolute paths for sibling folders named `vinfast_vf5` and `vinfast_herio` to
build elsewhere. The default traces 96 samples for the body. The taxi inherits the VF 5 cabin, including
the rain chart and the estimated blade sweep. The build also makes both traffic meshes.

The tyre is 195 mm wide on the taxi's narrower wheel. Its middle plane moves inward by 7.5 mm to meet
the VF 5 axle. The tread rolls on the 322 mm radius in the sheet. Check the taxi tyre at the 0.60 radian
traffic stop against the shared VF 5 lining and floor. A continuous sheet turns up at the
edge of each blade and right around the rim. The four vents have returns on their edges. The peak relief
of 11 mm and the gloss of the black plastic are estimates.

What photographs show to differ from the VF 5 Plus: black covers on 16 inch wheels, the name on the tailgate, and on the taxis the post between the doors in
the body's colour and a sign on the roof. Bumpers, lamps and body are the same. The sign is plain here, and no firm's mark is copied: a place hangs its own words.

In the build the taxi's own things have nodes of their own: `name_chrome` (the VF 5 has one too, with its own name), `post_paint` and `post_gap`, `sign_sign` and
`sign_signband`, and in each wheel `cover`, `black` and `rubber` in place of `rim`, `metal`, `black` and `rubber`.
