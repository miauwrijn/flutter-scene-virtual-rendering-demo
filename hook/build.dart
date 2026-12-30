import 'package:flutter_scene/build_hooks.dart';
import 'package:hooks/hooks.dart';

void main(List<String> args) {
  build(args, (input, output) async {
    await buildTargetShaderBundleJson(
      buildInput: input,
      buildOutput: output,
      manifestFileName: 'shaders/island.shaderbundle.json',
      glesLanguageVersion: 300,
    );
    await buildMaterials(
      buildInput: input,
      buildOutput: output,
      includeDirectories: [input.packageRoot.resolve('shaders/')],
    );
  });
}
