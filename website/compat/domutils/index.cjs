// cheerio-select 2 and css-select 5 expect the predicates that domutils 3
// re-exported. Remove this adapter when both consumers support domutils 4.
const { isTag, isCDATA, isText, isComment, isDocument, hasChildren } = require("domhandler");
module.exports = {
  ...require("domutils-current"),
  isTag, isCDATA, isText, isComment, isDocument, hasChildren,
};
