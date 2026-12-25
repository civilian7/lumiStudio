"""Validates report templates (XML) against the schema ReportXmlSchema wrote.
usage: check_xsd.py schema.xsd template.lumireport ...   exit code: how many are not valid"""
import sys
from lxml import etree

schema = etree.XMLSchema(etree.parse(sys.argv[1]))
failed = 0
for name in sys.argv[2:]:
    document = etree.parse(name)
    if schema.validate(document):
        print('ok  ', name)
    else:
        failed += 1
        print('FAIL', name)
        for error in schema.error_log:
            print('    line %d: %s' % (error.line, error.message))
sys.exit(failed)
