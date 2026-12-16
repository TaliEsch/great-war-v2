"""Print an evidence inventory, independent of whether W13 accepts the files."""
from tools.bellicourt import field, stage
from tools.bellicourt_start import check as gate
from tools.start_editor.isolate import MAPS, inputs
from tools.start_editor.join import join


def manifest():
    inputs()
    folder = gate.PRIVATE/'candidate'
    files = gate.candidate(folder)
    field.require(files[stage.FIELD] == join(), 'XML changed')
    print('sha256\tbytes\tprivate source\tproposed diagnostic target ONLY, no installation')
    for name, data in files.items():
        if name == stage.FIELD:
            target = 'Data/XML/'+name
        else:
            field.require(data == gate.read(MAPS/name), 'reopened copy differs')
            target = field.OBJECTS+name
        print(stage.digest(data), len(data), folder/name, target, sep='\t')


if __name__ == '__main__':
    manifest()
